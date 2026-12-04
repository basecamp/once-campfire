class Accounts::Imports::RetriesController < ApplicationController
  before_action :ensure_can_administer

  def create
    import = Import.find(params[:import_id])
    import.retry_later
    redirect_to account_import_url(import)
  end
end
