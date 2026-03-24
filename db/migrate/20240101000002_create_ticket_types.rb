class CreateTicketTypes < ActiveRecord::Migration[7.2]
  def change
    create_table :ticket_types do |t|
      t.references :event,        null: false, foreign_key: true
      t.string     :name,         null: false          # e.g. "General Admission", "VIP"
      t.text       :description
      t.integer    :price_cents,  null: false          # stored in cents to avoid float precision issues
      t.integer    :capacity,     null: false          # total available tickets
      t.integer    :sold_count,   null: false, default: 0  # atomic counter; source of truth for availability
      t.datetime   :sale_starts_at
      t.datetime   :sale_ends_at
      t.boolean    :active,       null: false, default: true

      t.timestamps
    end

    add_index :ticket_types, [:event_id, :active]
    # Enforce sold_count never goes negative or over capacity at the DB level
    add_check_constraint :ticket_types, "sold_count >= 0", name: "ticket_types_sold_count_non_negative"
    add_check_constraint :ticket_types, "sold_count <= capacity", name: "ticket_types_sold_count_within_capacity"
    add_check_constraint :ticket_types, "capacity > 0", name: "ticket_types_capacity_positive"
    add_check_constraint :ticket_types, "price_cents >= 0", name: "ticket_types_price_non_negative"
  end
end
