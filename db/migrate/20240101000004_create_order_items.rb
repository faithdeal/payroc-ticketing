class CreateOrderItems < ActiveRecord::Migration[7.2]
  def change
    create_table :order_items do |t|
      t.references :order,       null: false, foreign_key: true
      t.references :ticket_type, null: false, foreign_key: true
      t.integer    :quantity,    null: false
      # Price is SNAPSHOTTED at purchase time — price changes never affect past orders
      t.integer    :unit_price_cents, null: false
      t.integer    :subtotal_cents,   null: false

      t.timestamps
    end

    add_index :order_items, [:order_id, :ticket_type_id], unique: true
    add_check_constraint :order_items, "quantity > 0", name: "order_items_quantity_positive"
    add_check_constraint :order_items, "unit_price_cents >= 0", name: "order_items_unit_price_non_negative"
    add_check_constraint :order_items, "subtotal_cents >= 0", name: "order_items_subtotal_non_negative"
  end
end
