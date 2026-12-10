module UnsubscribesHelper
  def email_setting_description(setting)
    case setting
    when :email_notifications then "emails about missed messages"
    when :email_digests then "the daily digest"
    end
  end
end
