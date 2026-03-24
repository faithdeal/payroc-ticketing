class EventBlueprint < Blueprinter::Base
  identifier :id

  fields :name, :description, :venue, :location, :status

  field :starts_at do |event|
    event.starts_at.iso8601
  end

  field :ends_at do |event|
    event.ends_at.iso8601
  end

  field :created_at do |event|
    event.created_at.iso8601
  end

  view :with_ticket_types do
    association :ticket_types, blueprint: TicketTypeBlueprint
  end
end
