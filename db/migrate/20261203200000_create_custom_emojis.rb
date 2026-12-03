class CreateCustomEmojis < ActiveRecord::Migration[8.2]
  def change
    create_table :custom_emojis do |t|
      t.string :name, null: false, index: { unique: true }
      t.references :creator, foreign_key: { to_table: :users }

      t.timestamps
    end
  end
end
