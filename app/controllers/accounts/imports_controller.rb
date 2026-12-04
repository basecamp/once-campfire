class Accounts::ImportsController < ApplicationController
  before_action :ensure_can_administer
  before_action :ensure_no_import_running, only: %i[ new create ]
  before_action :set_import, only: :show

  def new
    @import = Import.new
  end

  def create
    @import = Import.create!(import_params)
    redirect_to account_import_url(@import)
  end

  def show
    if @import.completed?
      redirect_to room_url(Room.original)
    end
  end

  private
    def ensure_no_import_running
      if import = Import.running.last
        redirect_to account_import_url(import)
      end
    end

    def set_import
      @import = Import.find(params[:id])
    end

    def import_params
      params.require(:import).permit(:export)
    end
end
