class Users::AvatarsController < ApplicationController
  include ActiveStorage::Streaming, VariantServing

  rescue_from(ActiveSupport::MessageVerifier::InvalidSignature) { head :not_found }

  def show
    @user = User.from_avatar_token(params[:user_id])

    avatar_variant = @user.avatar_variant

    # Avatar URLs change with the avatar, so the redirect can be kept for hours
    if avatar_variant && stored_in_bucket?(avatar_variant)
      redirect_to_variant avatar_variant, max_age: 4.hours
    elsif stale?(etag: @user)
      expires_in 30.minutes, public: true, stale_while_revalidate: 1.week

      if avatar_variant
        send_variant avatar_variant, content_type: "image/webp"
      elsif @user.bot?
        render_default_bot
      else
        render_initials
      end
    end
  end

  def destroy
    Current.user.avatar.destroy
    redirect_to user_profile_url
  end

  private
    def render_default_bot
      send_file Rails.root.join("app/assets/images/default-bot-avatar.svg"), content_type: "image/svg+xml", disposition: :inline
    end

    def render_initials
      render formats: :svg
    end
end
