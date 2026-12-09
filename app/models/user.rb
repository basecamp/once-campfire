class User < ApplicationRecord
  include Avatar, Bannable, Bot, EmailVerification, Mentionable, Role, Transferable

  has_many :memberships, dependent: :delete_all
  has_many :rooms, through: :memberships

  has_many :reachable_messages, through: :rooms, source: :messages
  has_many :messages, dependent: :destroy, foreign_key: :creator_id

  has_many :push_subscriptions, class_name: "Push::Subscription", dependent: :delete_all

  has_many :boosts, dependent: :destroy, foreign_key: :booster_id
  has_many :custom_emojis, dependent: :nullify, foreign_key: :creator_id
  has_many :imports, dependent: :destroy, foreign_key: :creator_id
  has_many :searches, dependent: :delete_all

  has_many :sessions, dependent: :destroy
  has_many :bans, dependent: :destroy

  enum :status, %i[ active deactivated banned ], default: :active

  normalizes :email_address, with: -> { it.presence }

  PASSWORD_RESET_TOKEN_EXPIRES_IN = 15.minutes

  has_secure_password validations: false, reset_token: { expires_in: PASSWORD_RESET_TOKEN_EXPIRES_IN }
  validate :password_challenge_matches, if: :will_save_change_to_credentials?, unless: -> { password_challenge.nil? }

  after_create_commit :grant_membership_to_open_rooms
  after_update :sign_out_all_sessions, if: :saved_change_to_password_digest?

  scope :ordered, -> { order("LOWER(name)") }
  scope :filtered_by, ->(query) {
    if Campfire.db_adapter.sqlite?
      where("unicode_casefold(name) like unicode_casefold(?)", "%#{query}%")
    else
      where("lower(name) like lower(?)", "%#{query}%")
    end
  }

  # The token is checked inside the transaction, which holds SQLite's write lock, or the user's row on other databases,
  # so two resets with the same token can't both pass the check before either one changes the password. Uncached, so an
  # earlier lookup in the same request can't stand in for it.
  def self.reset_password(token, password)
    transaction do
      if user = uncached { active.lock.find_by_password_reset_token(token) }
        user.update!(password: password)
        user
      end
    end
  end

  def first_name
    name.split.first
  end

  def initials
    name.scan(/\b\w/).join
  end

  def title
    [ name, bio ].compact_blank.join(" – ")
  end

  def deactivate
    transaction do
      close_remote_connections

      memberships.without_direct_rooms.delete_all
      push_subscriptions.delete_all
      searches.delete_all
      sessions.delete_all

      update! status: :deactivated, email_address: deactived_email_address
    end
  end

  def reset_remote_connections
    close_remote_connections reconnect: true
  end

  private
    # The email address counts too, since a password reset goes to it: with it alone, whoever got into the account could
    # take it over for good.
    def will_save_change_to_credentials?
      will_save_change_to_password_digest? || will_save_change_to_email_address?
    end

    # The profile always sets password_challenge, and it's checked whenever the save would change the password or the
    # email address; scripts that reset one don't set it.
    def password_challenge_matches
      unless password_digest_was.present? && BCrypt::Password.new(password_digest_was).is_password?(password_challenge)
        errors.add :password_challenge, :invalid
      end
    end

    # A new password is how someone shuts out whoever else got into their account, so it ends every session, copies
    # of the changing browser's cookie included, and every push subscription; browsers still signed in post theirs
    # again. Connections close once that commits, registered on the transaction because a later save in it would
    # replace the saved change an after_commit condition reads.
    def sign_out_all_sessions
      sessions.delete_all
      push_subscriptions.delete_all
      self.class.current_transaction.after_commit { disconnect_signed_out_sessions }
    end

    # The password is saved by now, so a realtime service that can't be reached mustn't fail the change.
    def disconnect_signed_out_sessions
      reset_remote_connections
    rescue => error
      Rails.logger.warn "Could not disconnect remote connections after a password change: #{error.class}"
    end

    # One statement, which SQLite runs under the write lock, and other databases with the open rooms it reads locked,
    # so no room is closed between reading the open ones and inserting. A room that Room#destroy_later closes is either
    # closed before, and skipped, or after, and takes this membership away with the others. A room that granted itself
    # to every user when it was created is skipped too, as insert_all did.
    def grant_membership_to_open_rooms
      now = Time.current

      Membership.connection.execute Membership.sanitize_sql([ <<~SQL, id, now, now ])
        insert #{"ignore" if Campfire.db_adapter.mysql?} into memberships (room_id, user_id, created_at, updated_at)
        select id, ?, ?, ? from rooms where type = 'Rooms::Open' #{"for share" unless Campfire.db_adapter.sqlite?}
        #{"on conflict do nothing" unless Campfire.db_adapter.mysql?}
      SQL
    end

    def deactived_email_address
      email_address&.gsub(/@/, "-deactivated-#{SecureRandom.uuid}@")
    end

    def close_remote_connections(reconnect: false)
      ActionCable.server.remote_connections.where(current_user: self).disconnect reconnect: reconnect
    end
end
