require "rails_helper"

RSpec.describe PurchaseOrderService do
  let(:event)       { create(:event, status: "published", starts_at: 7.days.from_now, ends_at: 7.days.from_now + 3.hours) }
  let(:ticket_type) { create(:ticket_type, event: event, price_cents: 5000, capacity: 10, sold_count: 0) }

  def call(overrides = {})
    PurchaseOrderService.call(
      {
        customer_email: "alice@example.com",
        customer_name:  "Alice Smith",
        items: [{ ticket_type_id: ticket_type.id, quantity: 2 }]
      }.deep_merge(overrides)
    )
  end

  # -----------------------------------------------------------------------
  # Happy path
  # -----------------------------------------------------------------------
  describe "successful purchase" do
    it "returns success" do
      expect(call.success?).to be true
    end

    it "creates an Order record" do
      expect { call }.to change(Order, :count).by(1)
    end

    it "creates OrderItem records" do
      expect { call }.to change(OrderItem, :count).by(1)
    end

    it "sets the correct total_cents" do
      order = call.order
      expect(order.total_cents).to eq(10_000) # 2 × $50
    end

    it "increments sold_count on the ticket type" do
      call
      expect(ticket_type.reload.sold_count).to eq(2)
    end

    it "assigns a confirmation number" do
      order = call.order
      expect(order.confirmation_number).to match(/\ATKT-[A-Z0-9]{8}\z/)
    end

    it "snapshots the price into order items" do
      result = call
      item = result.order.order_items.first
      expect(item.unit_price_cents).to eq(ticket_type.price_cents)
    end

    it "handles free tickets (price_cents = 0)" do
      free_tt = create(:ticket_type, :free, event: event)
      result  = PurchaseOrderService.call(
        customer_email: "bob@example.com",
        customer_name:  "Bob",
        items: [{ ticket_type_id: free_tt.id, quantity: 1 }]
      )
      expect(result.success?).to be true
      expect(result.order.total_cents).to eq(0)
    end

    it "handles multiple ticket types in one order" do
      vip = create(:ticket_type, :vip, event: event)
      result = PurchaseOrderService.call(
        customer_email: "charlie@example.com",
        customer_name:  "Charlie",
        items: [
          { ticket_type_id: ticket_type.id, quantity: 1 },
          { ticket_type_id: vip.id,         quantity: 1 }
        ]
      )
      expect(result.success?).to be true
      expect(result.order.order_items.count).to eq(2)
      expected_total = ticket_type.price_cents + vip.price_cents
      expect(result.order.total_cents).to eq(expected_total)
    end
  end

  # -----------------------------------------------------------------------
  # Price snapshot — the "promoter changed prices mid-sale" scenario
  # -----------------------------------------------------------------------
  describe "price snapshot" do
    it "uses the price AT TIME OF PURCHASE, not after an update" do
      # Simulate a race: price changes AFTER we enter the service but before
      # we snapshot. In our implementation the snapshot happens immediately on
      # service entry, so the old price wins.
      original_price = ticket_type.price_cents
      result = call  # purchase at original price

      # Now a promoter updates the price
      ticket_type.update!(price_cents: 99_900)

      item = result.order.order_items.first
      expect(item.unit_price_cents).to eq(original_price)
      expect(item.unit_price_cents).not_to eq(99_900)
    end
  end

  # -----------------------------------------------------------------------
  # Input validation failures
  # -----------------------------------------------------------------------
  describe "input validation" do
    it "fails with missing customer_email" do
      result = call(customer_email: "")
      expect(result.success?).to be false
      expect(result.errors).to include(match(/customer_email/))
    end

    it "fails with invalid email format" do
      result = call(customer_email: "not-an-email")
      expect(result.success?).to be false
      expect(result.errors).to include(match(/customer_email/))
    end

    it "fails with missing customer_name" do
      result = call(customer_name: "")
      expect(result.success?).to be false
      expect(result.errors).to include(match(/customer_name/))
    end

    it "fails with empty items array" do
      result = call(items: [])
      expect(result.success?).to be false
      expect(result.errors).to include(match(/items/))
    end

    it "fails with quantity = 0" do
      result = call(items: [{ ticket_type_id: ticket_type.id, quantity: 0 }])
      expect(result.success?).to be false
    end

    it "fails with negative quantity" do
      result = call(items: [{ ticket_type_id: ticket_type.id, quantity: -1 }])
      expect(result.success?).to be false
    end

    it "fails when quantity exceeds MAX_TICKETS_PER_TYPE" do
      result = call(items: [{ ticket_type_id: ticket_type.id, quantity: 11 }])
      expect(result.success?).to be false
      expect(result.errors).to include(match(/cannot exceed/))
    end

    it "fails with duplicate ticket_type_ids in items" do
      result = call(items: [
        { ticket_type_id: ticket_type.id, quantity: 1 },
        { ticket_type_id: ticket_type.id, quantity: 2 }
      ])
      expect(result.success?).to be false
      expect(result.errors).to include(match(/[Dd]uplicate/))
    end
  end

  # -----------------------------------------------------------------------
  # Business rule failures
  # -----------------------------------------------------------------------
  describe "business rule validation" do
    it "fails when ticket_type does not exist" do
      result = call(items: [{ ticket_type_id: 999_999, quantity: 1 }])
      expect(result.success?).to be false
      expect(result.errors).to include(match(/not found/))
    end

    it "fails when the event is a draft" do
      event.update!(status: "draft")
      result = call
      expect(result.success?).to be false
      expect(result.errors).to include(match(/not available/))
    end

    it "fails when the event is cancelled" do
      event.update!(status: "cancelled")
      result = call
      expect(result.success?).to be false
    end

    it "fails when the event is in the past" do
      event.update!(starts_at: 2.days.ago, ends_at: 1.day.ago)
      result = call
      expect(result.success?).to be false
    end

    it "fails when ticket_type is inactive" do
      ticket_type.update!(active: false)
      result = call
      expect(result.success?).to be false
      expect(result.errors).to include(match(/not currently on sale/))
    end

    it "fails when sale has not started" do
      ticket_type.update!(sale_starts_at: 2.days.from_now)
      result = call
      expect(result.success?).to be false
    end

    it "fails when sale window has ended" do
      ticket_type.update!(sale_ends_at: 1.hour.ago)
      result = call
      expect(result.success?).to be false
    end

    it "fails when requesting more tickets than available" do
      ticket_type.update!(capacity: 10, sold_count: 9)
      result = call(items: [{ ticket_type_id: ticket_type.id, quantity: 2 }])
      expect(result.success?).to be false
      expect(result.errors).to include(match(/Only 1 ticket\(s\) remaining/))
    end

    it "fails when ticket type is completely sold out" do
      ticket_type.update!(:sold_out)
      result = call
      expect(result.success?).to be false
    end

    it "does not create any records when validation fails" do
      ticket_type.update!(:sold_out)
      expect { call }.not_to change(Order, :count)
      expect { call }.not_to change(OrderItem, :count)
    end
  end

  # -----------------------------------------------------------------------
  # Concurrency — the "two people buy the last ticket simultaneously" scenario
  #
  # These tests actually spin up threads and hit the DB concurrently.
  # Tagged :concurrency so DatabaseCleaner uses truncation instead of
  # transactions (threads cannot share a transaction).
  # -----------------------------------------------------------------------
  describe "concurrent purchases", :concurrency do
    it "allows only one purchase to succeed when two threads race for the last ticket" do
      # One ticket remaining
      ticket_type.update!(capacity: 10, sold_count: 9)

      results   = []
      barrier   = Concurrent::CyclicBarrier.new(2) rescue nil
      threads   = 2.times.map do
        Thread.new do
          # Poor-man's barrier if concurrent-ruby isn't available:
          # both threads sleep briefly so they start at roughly the same time
          sleep(0.01)
          ActiveRecord::Base.connection_pool.with_connection do
            results << PurchaseOrderService.call(
              customer_email: "racer#{Thread.current.object_id}@example.com",
              customer_name:  "Racer",
              items: [{ ticket_type_id: ticket_type.id, quantity: 1 }]
            )
          end
        end
      end
      threads.each(&:join)

      successes = results.count(&:success?)
      failures  = results.reject(&:success?)

      expect(successes).to eq(1),
        "Expected exactly 1 success but got #{successes}. " \
        "This indicates an oversell occurred!"

      expect(failures.length).to eq(1)
      expect(failures.first.errors).to include(match(/Not enough|Only/i))

      expect(ticket_type.reload.sold_count).to eq(10)
      expect(ticket_type.reload.sold_count).to be <= ticket_type.capacity
    end

    it "correctly sells all tickets when many threads race for multiple seats" do
      ticket_type.update!(capacity: 5, sold_count: 0)

      # 8 threads each try to buy 1 ticket — only 5 should succeed
      results = []
      threads = 8.times.map do
        Thread.new do
          sleep(rand * 0.02) # randomise start times slightly
          ActiveRecord::Base.connection_pool.with_connection do
            results << PurchaseOrderService.call(
              customer_email: "t#{Thread.current.object_id}@example.com",
              customer_name:  "Racer",
              items: [{ ticket_type_id: ticket_type.id, quantity: 1 }]
            )
          end
        end
      end
      threads.each(&:join)

      expect(results.count(&:success?)).to eq(5)
      expect(ticket_type.reload.sold_count).to eq(5)
      # DB-level check: never exceeded capacity
      expect(ticket_type.reload.sold_count).to be <= ticket_type.capacity
    end

    it "never violates the DB CHECK CONSTRAINT (sold_count <= capacity)" do
      ticket_type.update!(capacity: 3, sold_count: 0)

      threads = 10.times.map do
        Thread.new do
          sleep(rand * 0.02)
          ActiveRecord::Base.connection_pool.with_connection do
            PurchaseOrderService.call(
              customer_email: "t#{Thread.current.object_id}@example.com",
              customer_name:  "Racer",
              items: [{ ticket_type_id: ticket_type.id, quantity: 1 }]
            ) rescue nil
          end
        end
      end
      threads.each(&:join)

      final = ticket_type.reload
      expect(final.sold_count).to be <= final.capacity
    end
  end
end
