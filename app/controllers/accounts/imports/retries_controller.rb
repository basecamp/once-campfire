class Accounts::Imports::RetriesController < ApplicationController
  include OneImportAtATime

  before_action :ensure_can_administer
  before_action :ensure_no_import_running

  def create
    import = Import.find(params[:import_id])
    import.retry_later
    redirect_to account_import_url(import)
  end
end
