# Slack members become Campfire users: the user with the same email address when there is one, otherwise a new user
# without a password, who gets in through a sign-in link from an administrator or a password reset. People who aren't
# in the export's member list, such as Slack Connect guests, are kept as deactivated users so their messages keep their names.
class Import::Slack::People
  def initialize(members, import:)
    @members = members.index_by { it["id"] }
    @import = import
    @users = {}
  end

  def member(id)
    if @members.key?(id)
      self[id]
    end
  end

  def [](id, profile: nil)
    @users[id] ||= Import::Origin.find_or_create("slack/user/#{id}") { user_for(id, profile) }.tap { attach_avatar(it, id, profile) }
  end

  def author_of(message)
    if message["user"]
      self[message["user"], profile: message["user_profile"]]
    elsif name = message["username"] || message.dig("bot_profile", "name")
      bot_named(name)
    elsif message["bot_id"]
      app(message["bot_id"])
    else
      @import.creator
    end
  end

  private
    def user_for(id, profile)
      if id == "USLACKBOT"
        bot_named("Slackbot")
      elsif member = @members[id]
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
      elsif profile["email"].present? && (user = User.find_by("LOWER(email_address) = ?", profile["email"].downcase))
        user
      else
        create(name: name, email_address: profile["email"].presence, deactivated: member["deleted"])
      end
    end

    def stranger(id, profile)
      if profile
        create(name: name_from(profile, {}), deactivated: true)
      else
        create(name: "Slack member #{id}", deactivated: true)
      end
    end

    def name_from(profile, member)
      [ profile["real_name"], profile["display_name"], member["real_name"], member["name"], profile["name"] ].compact_blank.first
    end

    # Found by its id the next time, as an administrator is likely to give it a better name
    def app(id)
      @users["app/#{id}"] ||= Import::Origin.find_or_create("slack/app/#{id}") { bot_named("Slack app #{id}") }
    end

    def bot_named(name)
      @users["bot/#{name}"] ||= User.where(role: :bot).find_by(name: name) || User.create_bot!(name: name)
    end

    def create(name:, email_address: nil, deactivated: false)
      User.create!(name: name, email_address: email_address).tap do |user|
        if deactivated
          user.deactivate
        end
      end
    end

    # Downloaded outside the transaction that creates the user. People who already had an account keep their own.
    def attach_avatar(user, id, profile)
      if url = avatar_url(id, profile)
        Import::Avatar.new(user).attach { Import::Download.new(url, name: "avatar").file }
        @import.progressed
      end
    end

    def avatar_url(id, profile)
      if member = @members[id]
        member.dig("profile", "image_192")
      elsif profile
        profile["image_72"]
      end
    end
end
