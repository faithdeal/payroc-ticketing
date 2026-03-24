class OrderItemBlueprint < Blueprinter::Base
  identifier :id

  field :ticket_type_id
  field :quantity

  field :unit_price do |item|
    format("%.2f", item.unit_price_cents / 100.0)
  end

  field :unit_price_cents

  field :subtotal do |item|
    format("%.2f", item.subtotal_cents / 100.0)
  end

  field :subtotal_cents

  association :ticket_type, blueprint: TicketTypeBlueprint
end
