# Service object that encapsulates the entire ticket purchasing flow.
#
# Responsibilities:
#   1. Validate the event is purchasable
#   2. Validate each ticket type is on sale and has enough inventory
#   3. SNAPSHOT prices at time of purchase (so mid-sale price changes don't
#      affect customers currently checking out)
#   4. Atomically reserve inventory using a single UPDATE with a WHERE guard
#      (prevents the "two people buy the last ticket" race condition)
#   5. Build and persist the order + order items inside a single transaction
#
# Usage:
#   result = PurchaseOrderService.call(
#     customer_email: "alice@example.com",
#     customer_name:  "Alice Smith",
#     items: [
#       { ticket_type_id: 1, quantity: 2 },
#       { ticket_type_id: 3, quantity: 1 }
#     ]
#   )
#
#   if result.success?
#     render json: result.order
#   else
#     render json: { errors: result.errors }, status: :unprocessable_entity
#   end
#
class PurchaseOrderService
  Result = Struct.new(:success?, :order, :errors, keyword_init: true)

  MAX_TICKETS_PER_TYPE = 10

  def self.call(**kwargs)
    new(**kwargs).call
  end

  def initialize(customer_email:, customer_name:, items:)
    @customer_email = customer_email.to_s.downcase.strip
    @customer_name  = customer_name.to_s.strip
    @items          = items || []
    @errors         = []
  end

  def call
    validate_input
    return failure if @errors.any?

    order = nil

    ActiveRecord::Base.transaction do
      # -----------------------------------------------------------------
      # Step 1: Load and lock ticket types.
      #
      # We do NOT use SELECT ... FOR UPDATE here. Our reservation strategy
      # is a single atomic UPDATE with a capacity guard (see TicketType.reserve!),
      # which works correctly under READ COMMITTED without row-level locks.
      # Row locks would be needed only if we were doing a read-then-write
      # pattern, which we deliberately avoid.
      # -----------------------------------------------------------------
      ticket_type_ids = @items.map { |i| i[:ticket_type_id].to_i }
      ticket_types_by_id = TicketType
        .includes(:event)
        .where(id: ticket_type_ids)
        .index_by(&:id)

      validate_ticket_types(ticket_types_by_id)
      return failure if @errors.any?

      # -----------------------------------------------------------------
      # Step 2: Snapshot prices NOW, before any writes.
      # This is what prevents the "promoter raised prices mid-checkout" bug.
      # unit_price_cents is read from the DB here and frozen into the
      # order_items record — future price changes have zero effect.
      # -----------------------------------------------------------------
      line_items = build_line_items(@items, ticket_types_by_id)

      # -----------------------------------------------------------------
      # Step 3: Reserve inventory atomically.
      #
      # TicketType.reserve! issues:
      #   UPDATE ticket_types
      #   SET    sold_count = sold_count + ?
      #   WHERE  id = ?
      #   AND    sold_count + ? <= capacity
      #
      # If another request grabbed the last tickets between our validation
      # check above and this line, rows_updated will be 0 and we raise,
      # rolling back the transaction. No oversell is possible.
      # -----------------------------------------------------------------
      line_items.each do |item|
        TicketType.reserve!(item[:ticket_type_id], item[:quantity])
      end

      # -----------------------------------------------------------------
      # Step 4: Build and persist the order
      # -----------------------------------------------------------------
      total_cents = line_items.sum { |i| i[:subtotal_cents] }

      order = Order.create!(
        customer_email: @customer_email,
        customer_name:  @customer_name,
        total_cents:    total_cents,
        status:         "confirmed"
      )

      line_items.each do |item|
        order.order_items.create!(
          ticket_type_id:  item[:ticket_type_id],
          quantity:        item[:quantity],
          unit_price_cents: item[:unit_price_cents],
          subtotal_cents:  item[:subtotal_cents]
        )
      end

      order
    end

    success(order)
  rescue TicketType::InsufficientInventory => e
    failure([e.message])
  rescue TicketType::NotOnSale => e
    failure([e.message])
  rescue ActiveRecord::RecordInvalid => e
    failure(e.record.errors.full_messages)
  end

  private

  # ------------------------------------------------------------------
  # Input validation (before hitting the DB)
  # ------------------------------------------------------------------
  def validate_input
    if @customer_email.blank?
      @errors << "customer_email is required"
    elsif @customer_email !~ URI::MailTo::EMAIL_REGEXP
      @errors << "customer_email is invalid"
    end

    @errors << "customer_name is required" if @customer_name.blank?

    if @items.blank?
      @errors << "items cannot be empty"
      return
    end

    @items.each_with_index do |item, idx|
      prefix = "items[#{idx}]"

      unless item[:ticket_type_id].present?
        @errors << "#{prefix}.ticket_type_id is required"
      end

      qty = item[:quantity].to_i
      if qty <= 0
        @errors << "#{prefix}.quantity must be greater than 0"
      elsif qty > MAX_TICKETS_PER_TYPE
        @errors << "#{prefix}.quantity cannot exceed #{MAX_TICKETS_PER_TYPE} per ticket type"
      end
    end

    # Detect duplicate ticket_type_ids in a single order
    ids = @items.map { |i| i[:ticket_type_id].to_i }
    if ids.length != ids.uniq.length
      @errors << "Duplicate ticket_type_id entries are not allowed; combine quantities instead"
    end
  end

  # ------------------------------------------------------------------
  # Business rule validation (requires DB data)
  # ------------------------------------------------------------------
  def validate_ticket_types(ticket_types_by_id)
    @items.each do |item|
      tt_id = item[:ticket_type_id].to_i
      qty   = item[:quantity].to_i
      tt    = ticket_types_by_id[tt_id]

      unless tt
        @errors << "Ticket type ##{tt_id} not found"
        next
      end

      unless tt.event.available?
        @errors << "Event '#{tt.event.name}' is not available for purchase"
      end

      unless tt.on_sale?
        @errors << "Ticket type '#{tt.name}' is not currently on sale"
      end

      if tt.available_count < qty
        @errors << "Only #{tt.available_count} ticket(s) remaining for '#{tt.name}'"
      end
    end
  end

  # ------------------------------------------------------------------
  # Build line items with SNAPSHOTTED prices
  # ------------------------------------------------------------------
  def build_line_items(items, ticket_types_by_id)
    items.map do |item|
      tt  = ticket_types_by_id[item[:ticket_type_id].to_i]
      qty = item[:quantity].to_i
      # price_cents captured HERE — this is the snapshot
      {
        ticket_type_id:   tt.id,
        quantity:         qty,
        unit_price_cents: tt.price_cents,         # snapshot
        subtotal_cents:   tt.price_cents * qty
      }
    end
  end

  def success(order)
    Result.new(success?: true, order: order, errors: [])
  end

  def failure(msgs = @errors)
    Result.new(success?: false, order: nil, errors: Array(msgs))
  end
end
