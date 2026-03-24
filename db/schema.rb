# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[7.2].define(version: 2024_01_01_000004) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "plpgsql"

  create_table "events", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.string "venue", null: false
    t.string "location", null: false
    t.datetime "starts_at", null: false
    t.datetime "ends_at", null: false
    t.string "status", default: "published", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["starts_at"], name: "index_events_on_starts_at"
    t.index ["status"], name: "index_events_on_status"
  end

  create_table "order_items", force: :cascade do |t|
    t.bigint "order_id", null: false
    t.bigint "ticket_type_id", null: false
    t.integer "quantity", null: false
    t.integer "unit_price_cents", null: false
    t.integer "subtotal_cents", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["order_id", "ticket_type_id"], name: "index_order_items_on_order_id_and_ticket_type_id", unique: true
    t.index ["order_id"], name: "index_order_items_on_order_id"
    t.index ["ticket_type_id"], name: "index_order_items_on_ticket_type_id"
    t.check_constraint "quantity > 0", name: "order_items_quantity_positive"
    t.check_constraint "subtotal_cents >= 0", name: "order_items_subtotal_non_negative"
    t.check_constraint "unit_price_cents >= 0", name: "order_items_unit_price_non_negative"
  end

  create_table "orders", force: :cascade do |t|
    t.string "confirmation_number", null: false
    t.string "customer_email", null: false
    t.string "customer_name", null: false
    t.string "status", default: "confirmed", null: false
    t.integer "total_cents", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["confirmation_number"], name: "index_orders_on_confirmation_number", unique: true
    t.index ["customer_email"], name: "index_orders_on_customer_email"
    t.check_constraint "total_cents >= 0", name: "orders_total_cents_non_negative"
  end

  create_table "ticket_types", force: :cascade do |t|
    t.bigint "event_id", null: false
    t.string "name", null: false
    t.text "description"
    t.integer "price_cents", null: false
    t.integer "capacity", null: false
    t.integer "sold_count", default: 0, null: false
    t.datetime "sale_starts_at"
    t.datetime "sale_ends_at"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["event_id", "active"], name: "index_ticket_types_on_event_id_and_active"
    t.index ["event_id"], name: "index_ticket_types_on_event_id"
    t.check_constraint "capacity > 0", name: "ticket_types_capacity_positive"
    t.check_constraint "price_cents >= 0", name: "ticket_types_price_non_negative"
    t.check_constraint "sold_count <= capacity", name: "ticket_types_sold_count_within_capacity"
    t.check_constraint "sold_count >= 0", name: "ticket_types_sold_count_non_negative"
  end

  add_foreign_key "order_items", "orders"
  add_foreign_key "order_items", "ticket_types"
  add_foreign_key "ticket_types", "events"
end
