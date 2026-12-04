class Import::Avatar
  # Only people the import created, who have no password yet, and haven't got an avatar from an earlier run
  def self.wanted_by?(user)
    user.password_digest.nil? && !user.bot? && !user.avatar.attached?
  end

  def initialize(user)
    @user = user
  end

  def attach_from(url)
    if file = Import::Download.new(url, name: "avatar").file
      @user.avatar.attach(io: file, filename: "avatar")
    end
  end
end
