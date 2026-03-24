# == Schema Information
#
# Table name: orders
#
#  id                  :bigint           not null, primary key
#  confirmation_number :string           not null
#  customer_email      :string           not null
#  customer_name       :string           not null
#  status              :string           not null, default: "confirmed"
#  total_cents         :integer          not null, default: 0
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#

class Order < ApplicationRecord
  has_many :order_items, dependent: :destroy
  has_many :ticket_types, through: :order_items

  STATUSES = %w[confirmed cancelled].freeze

  validates :confirmation_number, presence: true, uniqueness: true
  validates :customer_email,      presence: true,
                                  format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :customer_name,       presence: true
  validates :status,              inclusion: { in: STATUSES }
  validates :total_cents,         numericality: { greater_than_or_equal_to: 0 }

  before_validation :generate_confirmation_number, on: :create

  scope :for_email, ->(email) { where(customer_email: email.downcase.strip) }

  private

  def generate_confirmation_number
    self.confirmation_number ||= loop do
      token = "TKT-#{SecureRandom.alphanumeric(8).upcase}"
      break token unless Order.exists?(confirmation_number: token)
    end
  end
end
