class Accounts::CustomEmojisController < ApplicationController
  before_action :ensure_can_add_custom_emoji, only: :create
  before_action :set_custom_emojis, only: %i[ index create ]
  before_action :set_custom_emoji, :ensure_can_remove_custom_emoji, only: :destroy

  def index
    @custom_emoji = CustomEmoji.new
  end

  def create
    @custom_emoji = CustomEmoji.new(custom_emoji_params)

    if @custom_emoji.save
      redirect_to account_custom_emojis_url
    else
      render_errors
    end
  rescue ActiveRecord::RecordNotUnique
    @custom_emoji.errors.add(:name, :taken)
    render_errors
  end

  def destroy
    @custom_emoji.destroy!
    redirect_to account_custom_emojis_url
  end

  private
    def render_errors
      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.replace("custom_emoji_errors", partial: "accounts/custom_emojis/errors", locals: { custom_emoji: @custom_emoji }), status: :unprocessable_content }
        format.html { render :index, status: :unprocessable_content }
      end
    end

    def set_custom_emojis
      @custom_emojis = CustomEmoji.with_attached_image.includes(:creator).ordered
    end

    def ensure_can_add_custom_emoji
      head :forbidden unless Current.account.custom_emoji_addable_by?(Current.user)
    end

    def set_custom_emoji
      @custom_emoji = CustomEmoji.find(params[:id])
    end

    def ensure_can_remove_custom_emoji
      head :forbidden unless Current.user.can_administer?(@custom_emoji)
    end

    def custom_emoji_params
      params.require(:custom_emoji).permit(:name, :image)
    end
end
