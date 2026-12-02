module Authorization
  private
    def ensure_can_administer
      head :forbidden unless Current.user.can_administer?
    end

    def ensure_not_guest
      head :forbidden if Current.user.guest?
    end
end
