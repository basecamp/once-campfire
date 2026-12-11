class CreatePushSubscriptionPresences < ActiveRecord::Migration[8.2]
  def change
    create_table :push_subscription_presences do |t|
      t.references :push_subscription, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :room, null: false, foreign_key: { on_delete: :cascade }
      t.integer :connections, null: false, default: 0
      t.datetime :connected_at, null: false
      t.timestamps
    end

    add_index :push_subscription_presences, %i[ push_subscription_id room_id ], unique: true
  end
end
