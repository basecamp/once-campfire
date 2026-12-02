class AddGuestJoinCodeToRooms < ActiveRecord::Migration[8.2]
  def change
    add_column :rooms, :guest_join_code, :string
    add_index :rooms, :guest_join_code, unique: true
  end
end
