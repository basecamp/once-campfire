class Accounts::LogosController < ApplicationController
  include ActionView::Helpers::AssetUrlHelper, ActiveStorage::Streaming, VariantServing

  allow_unauthenticated_access only: :show
  before_action :ensure_can_administer, only: :destroy

  def show
    logo_variant = Current.account&.logo_variant(logo_size)

    # Push notifications link to the logo without a version, so a new logo has to show up within minutes
    if logo_variant && stored_in_bucket?(logo_variant)
      redirect_to_variant logo_variant, max_age: 5.minutes
    elsif stale?(etag: Current.account)
      expires_in 5.minutes, public: true, stale_while_revalidate: 1.week

      if logo_variant
        send_variant logo_variant, content_type: "image/png"
      else
        send_stock_icon
      end
    end
  end

  def destroy
    Current.account.logo.destroy
    redirect_to edit_account_url
  end

  private
    def send_png_file(path)
      send_file path, content_type: "image/png", disposition: :inline
    end

    def send_stock_icon
      if small_logo?
        send_png_file logo_path("app-icon-192.png")
      else
        send_png_file logo_path("app-icon.png")
      end
    end

    def logo_size
      small_logo? ? :small : :large
    end

    def small_logo?
      params[:size] == "small"
    end

    def logo_path(filename)
      Rails.root.join("app/assets/images/logos/#{filename}")
    end
end
