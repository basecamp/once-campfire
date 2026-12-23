class CreateEmailNotifications < ActiveRecord::Migration[8.2]
  def change
    create_table :email_notifications do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.references :room, null: false, foreign_key: true, index: false
      t.references :message, null: false, foreign_key: true

      t.datetime :created_at, null: false
    end

    add_index :email_notifications, %i[ user_id room_id ]
    add_index :email_notifications, %i[ user_id created_at ]

    add_column :users, :settings, :json
    add_column :users, :email_notified_at, :datetime
    add_column :users, :digested_at, :datetime
    add_column :users, :next_digest_at, :datetime
    add_index :users, :next_digest_at

    # Everyone's first digest comes the morning after the upgrade, not right away
    up_only { execute "UPDATE users SET digested_at = CURRENT_TIMESTAMP" }
  end
end
