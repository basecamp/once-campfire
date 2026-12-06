class DeleteBlankWebhooks < ActiveRecord::Migration[8.2]
  def up
    execute "DELETE FROM webhooks WHERE url IS NULL OR TRIM(url, ' ' || char(9) || char(10) || char(13)) = ''"
  end
end
