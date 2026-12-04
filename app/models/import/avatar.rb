# Only people the import created, who have no password yet, get an avatar, and only once
class Import::Avatar
  def initialize(user)
    @user = user
  end

  def attach
    if wanted? && (file = yield)
      @user.avatar.attach(io: file, filename: "avatar")
    end
  end

  private
    def wanted?
      @user.password_digest.nil? && !@user.bot? && !@user.avatar.attached?
    end
end
