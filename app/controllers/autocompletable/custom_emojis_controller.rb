class Autocompletable::CustomEmojisController < ApplicationController
  def index
    @custom_emojis = find_custom_emojis.with_attached_image.ordered.limit(20)
    render layout: false
  end

  private
    def find_custom_emojis
      if filter.present?
        CustomEmoji.filtered_by(filter)
      else
        CustomEmoji.all
      end
    end

    def filter
      params[:filter].to_s
    end
end
