class CreateOrders < ActiveRecord::Migration[7.2]
  def change
    create_table :orders do |t|
      t.string     :confirmation_number, null: false
      t.string     :customer_email,      null: false
      t.string     :customer_name,       null: false
      t.string     :status,              null: false, default: "confirmed"
      t.integer    :total_cents,         null: false, default: 0

      t.timestamps
    end

    add_index :orders, :confirmation_number, unique: true
    add_index :orders, :customer_email
    add_check_constraint :orders, "total_cents >= 0", name: "orders_total_cents_non_negative"
  end
end
