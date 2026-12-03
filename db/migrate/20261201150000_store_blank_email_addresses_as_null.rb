class StoreBlankEmailAddressesAsNull < ActiveRecord::Migration[8.2]
  def up
    execute "UPDATE users SET email_address = NULL WHERE email_address = ''"
  end
end
