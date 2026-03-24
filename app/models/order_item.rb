# == Schema Information
#
# Table name: order_items
#
#  id               :bigint           not null, primary key
#  order_id         :bigint           not null
#  ticket_type_id   :bigint           not null
#  quantity         :integer          not null
#  unit_price_cents :integer          not null
#  subtotal_cents   :integer          not null
#  created_at       :datetime         not null
#  updated_at       :datetime         not null
#

class OrderItem < ApplicationRecord
  belongs_to :order
  belongs_to :ticket_type

  validates :quantity,         presence: true,
                               numericality: { greater_than: 0 }
  validates :unit_price_cents, presence: true,
                               numericality: { greater_than_or_equal_to: 0 }
  validates :subtotal_cents,   presence: true,
                               numericality: { greater_than_or_equal_to: 0 }

  before_validation :calculate_subtotal

  def unit_price
    unit_price_cents / 100.0
  end

  def subtotal
    subtotal_cents / 100.0
  end

  private

  def calculate_subtotal
    return unless quantity && unit_price_cents
    self.subtotal_cents = quantity * unit_price_cents
  end
end
