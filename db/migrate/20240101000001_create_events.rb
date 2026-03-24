class CreateEvents < ActiveRecord::Migration[7.2]
  def change
    create_table :events do |t|
      t.string  :name,        null: false
      t.text    :description
      t.string  :venue,       null: false
      t.string  :location,    null: false
      t.datetime :starts_at,  null: false
      t.datetime :ends_at,    null: false
      t.string  :status,      null: false, default: "published"

      t.timestamps
    end

    add_index :events, :starts_at
    add_index :events, :status
  end
end
