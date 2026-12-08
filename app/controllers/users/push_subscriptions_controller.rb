class Users::PushSubscriptionsController < ApplicationController
  before_action :set_push_subscriptions

  def index
  end

  def create
    subscription = @push_subscriptions.find_or_initialize_by(push_subscription_params)
    subscription.user_agent = request.user_agent if subscription.new_record?

    # Existing endpoints must pass current validations too
    if subscription.valid?
      head register_while_signed_in(subscription) ? :ok : :unauthorized
    else
      head :unprocessable_entity
    end
  end

  def destroy
    @push_subscriptions.destroy_by(id: params[:id])
    redirect_to user_push_subscriptions_url
  end

  private
    def set_push_subscriptions
      @push_subscriptions = Current.user.push_subscriptions
    end

    # A password change ends every session and subscription. A request that authenticated just before it mustn't
    # put one back, so the session is checked under the same lock as the save: SQLite's write lock, or the user's row
    # on other databases, which a password change updates. The endpoint is looked up again there, past the query cache,
    # so two tabs posting at once register it once. Validation, which resolves the endpoint's address, runs before
    # taking the lock.
    def register_while_signed_in(subscription)
      Push::Subscription.uncached do
        Push::Subscription.transaction do
          User.lock.find(Current.user.id)

          if Session.exists?(Current.session.id)
            if existing = @push_subscriptions.find_by(push_subscription_params)
              existing.touch
            else
              subscription.save!(validate: false)
            end
          end
        end
      end
    end

    def push_subscription_params
      params.require(:push_subscription).permit(:endpoint, :p256dh_key, :auth_key)
    end
end
