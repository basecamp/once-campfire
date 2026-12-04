class Accounts::ImportsController < ApplicationController
  before_action :ensure_can_administer

  def new
    @import = Import.new
  end

  def create
    @import = Import.create!(import_params)
    redirect_to account_import_url(@import)
  end

  def show
    @import = Import.find(params[:id])
    redirect_to room_url(Room.original) if @import.completed?
  end

  private
    def import_params
      params.require(:import).permit(:export)
    end
end
