# Discord doesn't share email addresses, so every author becomes a new Campfire user without one. They get in
# through a sign-in link from an administrator.
class Import::Discord::People
  def initialize
    @users = {}
  end

  def [](member)
    @users[member["id"]] ||= find_or_remember(member)
  end

  def author_of(message)
    self[message["author"]]
  end

  def display_name(member)
    member["nickname"].presence || member["name"]
  end

  private
    def find_or_remember(member)
      key = "discord/user/#{member["id"]}"

      if user = Import::Origin.record_for(key)
        user
      else
        Import::Origin.remember key, create(member)
      end
    end

    def create(member)
      if member["isBot"]
        User.create_bot!(name: display_name(member))
      else
        User.create!(name: display_name(member)).tap { attach_avatar(it, member["avatarUrl"]) }
      end
    end

    def attach_avatar(user, url)
      if url&.match?(/\Ahttps?:/i) && (file = Import::Download.new(url, name: File.basename(URI.parse(url).path)).file)
        user.avatar.attach(io: file, filename: File.basename(URI.parse(url).path))
      end
    end
end
