# == Schema Information
#
# Table name: events
#
#  id          :bigint           not null, primary key
#  name        :string           not null
#  description :text
#  venue       :string           not null
#  location    :string           not null
#  starts_at   :datetime         not null
#  ends_at     :datetime         not null
#  status      :string           not null, default: "published"
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#

class Event < ApplicationRecord
  has_many :ticket_types, dependent: :destroy
  has_many :order_items, through: :ticket_types

  STATUSES = %w[draft published cancelled].freeze

  validates :name,       presence: true
  validates :venue,      presence: true
  validates :location,   presence: true
  validates :starts_at,  presence: true
  validates :ends_at,    presence: true
  validates :status,     inclusion: { in: STATUSES }
  validate  :ends_after_starts

  scope :published,  -> { where(status: "published") }
  scope :upcoming,   -> { where("starts_at > ?", Time.current).order(:starts_at) }
  scope :with_available_tickets, -> {
    joins(:ticket_types)
      .where(ticket_types: { active: true })
      .where("ticket_types.sold_count < ticket_types.capacity")
      .distinct
  }

  def available?
    status == "published" && starts_at > Time.current
  end

  private

  def ends_after_starts
    return unless starts_at && ends_at
    errors.add(:ends_at, "must be after starts_at") if ends_at <= starts_at
  end
end
