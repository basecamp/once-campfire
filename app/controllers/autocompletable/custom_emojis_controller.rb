class Autocompletable::CustomEmojisController < ApplicationController
  def index
    @custom_emojis = find_custom_emojis.with_attached_image.ordered
    render layout: false
  end

  private
    def find_custom_emojis
      if params[:filter].present?
        CustomEmoji.filtered_by(params[:filter])
      else
        CustomEmoji.all
      end
    end
end
