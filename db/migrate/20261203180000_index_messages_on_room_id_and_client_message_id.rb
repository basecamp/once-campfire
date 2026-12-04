class IndexMessagesOnRoomIdAndClientMessageId < ActiveRecord::Migration[8.2]
  def change
    add_index :messages, [ :room_id, :client_message_id ]
  end
end
