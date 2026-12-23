Rails.application.routes.draw do
  root "welcome#show"

  resource :first_run

  resource :session do
    scope module: "sessions" do
      resources :password_resets, only: %i[ new create show update ], param: :token
      resources :transfers, only: %i[ show update ], param: :token
    end
  end

  # Mail apps unsubscribe by POSTing to the very address in the email's header (RFC 8058)
  get  "email_unsubscribes/:token", to: "email_unsubscribes#show", as: :email_unsubscribe
  post "email_unsubscribes/:token", to: "email_unsubscribes#create"

  resource :account do
    scope module: "accounts" do
      resources :users

      resources :bots do
        scope module: "bots" do
          resource :key, only: :update
        end
      end

      resource :join_code, only: :create
      resource :logo, only: %i[ show destroy ]
      resource :custom_styles, only: %i[ show edit update ]
      resources :custom_emojis, only: %i[ index create destroy ]
      resources :imports, only: %i[ new create show ] do
        scope module: "imports" do
          resource :retry, only: :create
        end
      end
    end
  end

  direct :fresh_account_logo do |options|
    route_for :account_logo, v: Current.account&.updated_at&.to_fs(:number), size: options[:size]
  end

  direct :fresh_custom_styles do |options|
    route_for :account_custom_styles, v: Current.account&.updated_at&.to_fs(:epoch)
  end

  get "join/:join_code", to: "users#new", as: :join
  post "join/:join_code", to: "users#create"
  get "join/:join_code/email_verification", to: "users/email_verifications#new", as: :join_email_verification
  post "join/:join_code/email_verification", to: "users/email_verifications#create"

  resources :qr_code, only: :show

  resources :users, only: :show do
    scope module: "users" do
      resource :avatar, only: %i[ show destroy ]
      resource :ban, only: %i[ create destroy ]

      scope defaults: { user_id: "me" } do
        resource :sidebar, only: :show
        resource :profile
        resource :time_zone, only: :update
        resources :email_address_changes, only: %i[ show update ], param: :token
        resources :push_subscriptions do
          scope module: "push_subscriptions" do
            resources :test_notifications, only: :create
          end
        end
      end
    end
  end

  namespace :autocompletable do
    resources :custom_emojis, only: :index
    resources :users, only: :index
  end

  direct :fresh_user_avatar do |user, options|
    route_for :user_avatar, user.avatar_token, v: user.updated_at.to_fs(:number)
  end

  resources :rooms do
    resources :messages

    nested do
      scope path: "bot", as: :bot_api, defaults: { format: :json } do
        resources :messages, controller: "messages/by_bots", only: %i[ index create update destroy ] do
          resources :boosts, controller: "messages/boosts/by_bots", only: %i[ create destroy ]
        end
      end

      scope path: ":bot_key", as: :bot, defaults: { format: :json } do
        resources :messages, controller: "messages/by_bots", only: %i[ index create update destroy ] do
          resources :boosts, controller: "messages/boosts/by_bots", only: %i[ create destroy ]
        end
      end
    end

    scope module: "rooms" do
      resource :refresh, only: :show
      resource :involvement, only: %i[ show update ]
    end

    get "@:message_id", to: "rooms#show", as: :at_message
  end

  namespace :rooms do
    resources :opens
    resources :closeds
    resources :directs
  end

  resources :messages do
    scope module: "messages" do
      resources :boosts
    end
  end

  resources :searches, only: %i[ index create ] do
    delete :clear, on: :collection
  end

  resource :unfurl_link, only: :create

  get "webmanifest"    => "pwa#manifest"
  get "service-worker" => "pwa#service_worker"

  get "up" => "rails/health#show", as: :rails_health_check

  mount Mailbin::Engine => :mailbin if Rails.env.development?
end
