class Users::TimeZonesController < ApplicationController
  def update
    if ActiveSupport::TimeZone[params[:time_zone].to_s]
      Current.user.update!(settings: { time_zone: params[:time_zone] })
      head :no_content
    else
      head :unprocessable_entity
    end
  end
end
