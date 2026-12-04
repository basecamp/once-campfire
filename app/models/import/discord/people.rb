# Discord doesn't share email addresses, so every author becomes a new Campfire user without one. They get in
# through a sign-in link from an administrator.
class Import::Discord::People
  def initialize(import:, file_for:)
    @import, @file_for = import, file_for
    @users = {}
  end

  def [](member, path:)
    @users[member["id"]] ||= Import::Origin.find_or_create("discord/user/#{member["id"]}") { create(member) }.tap do |user|
      attach_avatar user, member["avatarUrl"], path
    end
  end

  def author_of(message, path:)
    self[message["author"], path: path]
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

    # A remote address, or the path of a file in the export when it was made with "Download assets"
    def attach_avatar(user, url, path)
      if url.present?
        Import::Avatar.new(user).attach { @file_for.call(path, url, name: "avatar") }
        @import.progressed
      end
    end
end
