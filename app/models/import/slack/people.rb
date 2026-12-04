# Slack members become Campfire users: the user with the same email address when there is one, otherwise a new user
# without a password, who gets in through a sign-in link from an administrator or a password reset. People who aren't
# in the export's member list, such as Slack Connect guests, are kept as deactivated users so their messages keep their names.
class Import::Slack::People
  def initialize(members, fallback:)
    @members = members.index_by { it["id"] }
    @fallback = fallback
    @users = {}
  end

  def member(id)
    if @members.key?(id)
      self[id]
    end
  end

  def [](id, profile: nil)
    @users[id] ||= find_or_remember(id) { user_for(id, profile) }
  end

  def author_of(message)
    if message["user"]
      self[message["user"], profile: message["user_profile"]]
    elsif name = message["username"] || message.dig("bot_profile", "name")
      bot_named(name)
    else
      @fallback
    end
  end

  private
    def find_or_remember(id)
      key = "slack/user/#{id}"

      if user = Import::Origin.record_for(key)
        user
      else
        Import::Origin.remember key, yield
      end
    end

    def user_for(id, profile)
      if member = @members[id]
        member_user(member)
      else
        stranger(id, profile)
      end
    end

    def member_user(member)
      profile = member.fetch("profile", {})
      name = name_from(profile, member)

      if member["is_bot"]
        bot_named(name)
      elsif user = User.find_by(email_address: profile["email"].presence)
        user
      else
        create(name: name, email_address: profile["email"].presence, avatar_url: profile["image_192"], deactivated: member["deleted"])
      end
    end

    def stranger(id, profile)
      if profile
        create(name: name_from(profile, {}), avatar_url: profile["image_72"], deactivated: true)
      else
        create(name: "Slack member #{id}", deactivated: true)
      end
    end

    def name_from(profile, member)
      [ profile["real_name"], profile["display_name"], member["real_name"], member["name"], profile["name"] ].compact_blank.first
    end

    def bot_named(name)
      @users["bot/#{name}"] ||= User.where(role: :bot).find_by(name: name) || User.create_bot!(name: name)
    end

    def create(name:, email_address: nil, avatar_url: nil, deactivated: false)
      User.create!(name: name, email_address: email_address).tap do |user|
        attach_avatar user, avatar_url

        if deactivated
          user.deactivate
        end
      end
    end

    def attach_avatar(user, url)
      if url && (file = Import::Download.new(url, name: File.basename(URI.parse(url).path)).file)
        user.avatar.attach(io: file, filename: File.basename(URI.parse(url).path))
      end
    end
end
