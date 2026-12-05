class DeleteBlankWebhooks < ActiveRecord::Migration[8.2]
  def up
    execute "DELETE FROM webhooks WHERE url IS NULL OR TRIM(url) = ''"
  end
end
