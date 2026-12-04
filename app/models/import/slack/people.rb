# Slack members become Campfire users: the user with the same email address when there is one, otherwise a new user
# without a password, who gets in through a sign-in link from an administrator or a password reset.
class Import::Slack::People
  def initialize(members, fallback:)
    @members = Array(members).index_by { it["id"] }
    @fallback = fallback
    @users = {}
  end

  def [](id)
    if member = @members[id]
      @users[id] ||= user_for(member)
    end
  end

  def author_of(message)
    self[message["user"]] || bot_named(message["username"] || message.dig("bot_profile", "name")) || @fallback
  end

  private
    def user_for(member)
      profile = member["profile"] || {}
      name = profile["real_name"].presence || profile["display_name"].presence || member["real_name"].presence || member["name"]

      if member["is_bot"]
        bot_named(name)
      else
        find_or_create(name: name, email_address: profile["email"].presence, deleted: member["deleted"], avatar_url: profile["image_192"])
      end
    end

    def bot_named(name)
      if name.present?
        @users["bot:#{name}"] ||= User.where(role: :bot).find_by(name: name) || User.create_bot!(name: name)
      end
    end

    def find_or_create(name:, email_address:, deleted:, avatar_url:)
      (email_address && User.find_by(email_address: email_address)) || User.create!(name: name, email_address: email_address).tap do |user|
        attach_avatar(user, avatar_url)
        user.deactivate if deleted
      end
    end

    def attach_avatar(user, url)
      if url && (file = Import::Download.new(url).file)
        user.avatar.attach(io: file, filename: File.basename(URI.parse(url).path))
      end
    end
end
