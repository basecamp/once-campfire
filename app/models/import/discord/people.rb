# Discord doesn't share email addresses, so every author becomes a new Campfire user without one. They get in
# through a sign-in link from an administrator.
class Import::Discord::People
  def initialize(archive)
    @archive = archive
    @users = {}
  end

  def [](member)
    @users[member["id"]] ||= if member["isBot"]
      User.where(role: :bot).find_by(name: display_name(member)) || User.create_bot!(name: display_name(member))
    else
      User.create!(name: display_name(member)).tap { attach_avatar(it, member["avatarUrl"]) }
    end
  end

  def author_of(message)
    self[message["author"]]
  end

  def display_name(member)
    member["nickname"].presence || member["name"]
  end

  private
    def attach_avatar(user, url)
      if url&.match?(/\Ahttps?:/i) && (file = Import::Download.new(url).file)
        user.avatar.attach(io: file, filename: File.basename(URI.parse(url).path))
      end
    end
end
