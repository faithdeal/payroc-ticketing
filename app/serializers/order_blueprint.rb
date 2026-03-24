class OrderBlueprint < Blueprinter::Base
  identifier :id

  fields :confirmation_number, :customer_email, :customer_name, :status

  field :total do |order|
    format("%.2f", order.total_cents / 100.0)
  end

  field :total_cents

  field :created_at do |order|
    order.created_at.iso8601
  end

  view :with_items do
    association :order_items, blueprint: OrderItemBlueprint, name: :items
  end
end
