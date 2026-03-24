class TicketTypeBlueprint < Blueprinter::Base
  identifier :id

  fields :name, :description, :capacity, :sold_count, :active

  field :price do |tt|
    format("%.2f", tt.price_cents / 100.0)
  end

  field :price_cents

  field :available_count do |tt|
    tt.available_count
  end

  field :sold_out do |tt|
    tt.sold_out?
  end

  field :on_sale do |tt|
    tt.on_sale?
  end

  field :sale_starts_at do |tt|
    tt.sale_starts_at&.iso8601
  end

  field :sale_ends_at do |tt|
    tt.sale_ends_at&.iso8601
  end
end
