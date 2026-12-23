module EmailUnsubscribesHelper
  def email_unsubscribe_description(setting)
    case setting
    when :email_notifications then "emails about missed messages"
    when :email_digests then "digest emails"
    end
  end
end
