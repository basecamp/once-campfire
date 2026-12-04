# Discord doesn't share email addresses, so every author becomes a new Campfire user without one. They get in
# through a sign-in link from an administrator.
class Import::Discord::People
  def initialize
    @users = {}
  end

  def [](member)
    @users[member["id"]] ||= Import::Origin.find_or_create("discord/user/#{member["id"]}") { create(member) }.tap do |user|
      attach_avatar user, member["avatarUrl"]
    end
  end

  def author_of(message)
    self[message["author"]]
  end

  def display_name(member)
    member["nickname"].presence || member["name"]
  end

  private
    def create(member)
      if member["isBot"]
        User.create_bot!(name: display_name(member))
      else
        User.create!(name: display_name(member))
      end
    end

    def attach_avatar(user, url)
      if url&.match?(/\Ahttps?:/i) && Import::Avatar.wanted_by?(user)
        Import::Avatar.new(user).attach_from(url)
      end
    end
end
