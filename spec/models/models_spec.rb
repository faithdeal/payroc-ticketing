require "rails_helper"

RSpec.describe TicketType, type: :model do
  describe "validations" do
    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_presence_of(:price_cents) }
    it { is_expected.to validate_presence_of(:capacity) }
    it { is_expected.to validate_numericality_of(:price_cents).is_greater_than_or_equal_to(0) }
    it { is_expected.to validate_numericality_of(:capacity).is_greater_than(0) }
  end

  describe "associations" do
    it { is_expected.to belong_to(:event) }
    it { is_expected.to have_many(:order_items) }
  end

  describe "#available_count" do
    it "returns capacity minus sold_count" do
      tt = build(:ticket_type, capacity: 100, sold_count: 37)
      expect(tt.available_count).to eq(63)
    end
  end

  describe "#sold_out?" do
    it "returns true when sold_count equals capacity" do
      tt = build(:ticket_type, capacity: 10, sold_count: 10)
      expect(tt.sold_out?).to be true
    end

    it "returns false when inventory remains" do
      tt = build(:ticket_type, capacity: 10, sold_count: 9)
      expect(tt.sold_out?).to be false
    end
  end

  describe "#on_sale?" do
    it "returns true for an active ticket type with no sale window" do
      tt = build(:ticket_type, active: true)
      expect(tt.on_sale?).to be true
    end

    it "returns false when inactive" do
      tt = build(:ticket_type, :inactive)
      expect(tt.on_sale?).to be false
    end

    it "returns false when sale has not started" do
      tt = build(:ticket_type, :sale_not_started)
      expect(tt.on_sale?).to be false
    end

    it "returns false when sale window has ended" do
      tt = build(:ticket_type, :sale_ended)
      expect(tt.on_sale?).to be false
    end
  end

  describe ".reserve!" do
    let!(:ticket_type) { create(:ticket_type, capacity: 10, sold_count: 0) }

    it "increments sold_count by the requested quantity" do
      TicketType.reserve!(ticket_type.id, 3)
      expect(ticket_type.reload.sold_count).to eq(3)
    end

    it "raises InsufficientInventory when requesting more than available" do
      expect {
        TicketType.reserve!(ticket_type.id, 11)
      }.to raise_error(TicketType::InsufficientInventory)
    end

    it "does not change sold_count on failure" do
      expect {
        TicketType.reserve!(ticket_type.id, 11) rescue nil
      }.not_to change { ticket_type.reload.sold_count }
    end

    it "raises when requesting exactly 1 more than available" do
      ticket_type.update!(sold_count: 9, capacity: 10)
      expect {
        TicketType.reserve!(ticket_type.id, 2)
      }.to raise_error(TicketType::InsufficientInventory)
    end

    it "succeeds when requesting exactly the remaining count" do
      ticket_type.update!(sold_count: 8, capacity: 10)
      expect { TicketType.reserve!(ticket_type.id, 2) }.not_to raise_error
      expect(ticket_type.reload.sold_count).to eq(10)
    end
  end

  describe ".release!" do
    it "decrements sold_count" do
      tt = create(:ticket_type, capacity: 10, sold_count: 5)
      TicketType.release!(tt.id, 3)
      expect(tt.reload.sold_count).to eq(2)
    end

    it "does not go below zero" do
      tt = create(:ticket_type, capacity: 10, sold_count: 2)
      TicketType.release!(tt.id, 5)
      expect(tt.reload.sold_count).to eq(2) # WHERE guard prevents negative
    end
  end
end

RSpec.describe Order, type: :model do
  describe "validations" do
    it { is_expected.to validate_presence_of(:customer_email) }
    it { is_expected.to validate_presence_of(:customer_name) }
  end

  describe "auto-generates confirmation_number" do
    it "sets a TKT- prefixed confirmation number on create" do
      order = create(:order)
      expect(order.confirmation_number).to match(/\ATKT-[A-Z0-9]{8}\z/)
    end

    it "generates unique confirmation numbers" do
      orders = create_list(:order, 10)
      numbers = orders.map(&:confirmation_number)
      expect(numbers.uniq.length).to eq(10)
    end
  end
end

RSpec.describe OrderItem, type: :model do
  describe "subtotal calculation" do
    it "automatically calculates subtotal_cents" do
      tt    = create(:ticket_type, price_cents: 5000)
      item  = build(:order_item, ticket_type: tt, quantity: 3, unit_price_cents: 5000)
      item.valid?
      expect(item.subtotal_cents).to eq(15_000)
    end
  end
end

RSpec.describe Event, type: :model do
  describe "validations" do
    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_presence_of(:venue) }
    it { is_expected.to validate_presence_of(:starts_at) }

    it "requires ends_at to be after starts_at" do
      event = build(:event, starts_at: 1.day.from_now, ends_at: 1.hour.from_now)
      expect(event).not_to be_valid
      expect(event.errors[:ends_at]).to include("must be after starts_at")
    end
  end

  describe "#available?" do
    it "returns true for a published future event" do
      event = build(:event, status: "published", starts_at: 1.day.from_now)
      expect(event.available?).to be true
    end

    it "returns false for a draft event" do
      event = build(:event, :draft)
      expect(event.available?).to be false
    end

    it "returns false for a past event" do
      event = build(:event, :past, status: "published")
      expect(event.available?).to be false
    end
  end
end
