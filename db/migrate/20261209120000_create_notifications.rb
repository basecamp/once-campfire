class CreateNotifications < ActiveRecord::Migration[8.2]
  def change
    create_table :notifications do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.references :room, null: false, foreign_key: true, index: false
      t.references :message, null: false, foreign_key: true

      t.datetime :created_at, null: false
    end

    add_index :notifications, %i[ user_id room_id ]
    add_index :notifications, %i[ user_id created_at ]

    add_column :users, :settings, :json
    add_column :users, :digested_at, :datetime
  end
end
