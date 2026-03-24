# == Schema Information
#
# Table name: ticket_types
#
#  id             :bigint           not null, primary key
#  event_id       :bigint           not null
#  name           :string           not null
#  description    :text
#  price_cents    :integer          not null
#  capacity       :integer          not null
#  sold_count     :integer          not null, default: 0
#  sale_starts_at :datetime
#  sale_ends_at   :datetime
#  active         :boolean          not null, default: true
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#

class TicketType < ApplicationRecord
  belongs_to :event
  has_many   :order_items, dependent: :restrict_with_error

  validates :name,        presence: true
  validates :price_cents, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :capacity,    presence: true, numericality: { greater_than: 0 }
  validates :sold_count,  numericality: { greater_than_or_equal_to: 0 }

  scope :active,     -> { where(active: true) }
  scope :on_sale,    -> {
    now = Time.current
    active
      .where("sale_starts_at IS NULL OR sale_starts_at <= ?", now)
      .where("sale_ends_at   IS NULL OR sale_ends_at   >= ?", now)
  }
  scope :available,  -> { on_sale.where("sold_count < capacity") }

  # Human-readable price helpers
  def price
    price_cents / 100.0
  end

  def available_count
    capacity - sold_count
  end

  def sold_out?
    sold_count >= capacity
  end

  def on_sale?
    return false unless active
    now = Time.current
    before_start = sale_starts_at && sale_starts_at > now
    after_end    = sale_ends_at   && sale_ends_at   < now
    !before_start && !after_end
  end

  # ---------------------------------------------------------------------------
  # Concurrency-safe inventory reservation using UPDATE ... RETURNING
  #
  # Strategy: optimistic atomic increment via a single UPDATE with a WHERE
  # guard that checks the capacity constraint. If 0 rows are updated, the
  # inventory was exhausted and we raise InsufficientInventory.
  #
  # This is intentionally NOT done with a SELECT + UPDATE pair, which would
  # create a TOCTOU (time-of-check/time-of-use) race condition even inside a
  # transaction under the default READ COMMITTED isolation level.
  #
  # The DB-level CHECK CONSTRAINT (sold_count <= capacity) acts as a final
  # safety net in case of bugs or direct DB writes.
  # ---------------------------------------------------------------------------
  def self.reserve!(ticket_type_id, quantity)
    rows_updated = where(id: ticket_type_id)
      .where("sold_count + ? <= capacity", quantity)
      .update_all("sold_count = sold_count + #{quantity.to_i}")

    if rows_updated == 0
      raise TicketType::InsufficientInventory,
            "Not enough tickets available for ticket_type ##{ticket_type_id}"
    end

    true
  end

  # Called on order cancellation (future use)
  def self.release!(ticket_type_id, quantity)
    where(id: ticket_type_id)
      .where("sold_count - ? >= 0", quantity)
      .update_all("sold_count = sold_count - #{quantity.to_i}")
  end

  class InsufficientInventory < StandardError; end
  class NotOnSale < StandardError; end
end
