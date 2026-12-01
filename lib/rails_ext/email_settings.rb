# Email settings from the environment. ONCE passes the fields left blank on its Email screen as empty strings,
# so a blank value counts as unset.
class EmailSettings
  def initialize(env)
    @env = env
  end

  def enabled?
    !switched_off? && missing.none?
  end

  # Partly set up, so whoever runs it most likely expects email to work
  def incomplete?
    !switched_off? && smtp_address.present? && missing.any?
  end

  def status
    if switched_off?
      "Email is off because SMTP_ENABLED is false"
    elsif smtp_address.blank?
      "Email is off because SMTP_ADDRESS isn't set"
    elsif base_url.present? && base_url_options.nil?
      "Email is off because BASE_URL isn't a full address like https://chat.example.com"
    elsif missing.any?
      "Email is off because these aren't set: #{missing.to_sentence}"
    else
      "Email is on, sending through #{smtp_address}"
    end
  end

  def from_address
    value "MAILER_FROM_ADDRESS"
  end

  # Links in emails use the public address, never the request's host, which a client can set
  def url_options
    if base_url.present?
      base_url_options
    else
      tls_domain_url_options
    end
  end

  def smtp_settings
    settings = {
      address: smtp_address,
      port: value("SMTP_PORT") || 587,
      domain: value("SMTP_DOMAIN"),
      tls: value("SMTP_TLS") == "true",
      openssl_verify_mode: value("SMTP_SSL_VERIFY_MODE")
    }

    if user_name = value("SMTP_USERNAME")
      settings.merge user_name: user_name, password: value("SMTP_PASSWORD"), authentication: value("SMTP_AUTHENTICATION") || "plain"
    else
      settings
    end
  end

  private
    def switched_off?
      value("SMTP_ENABLED") == "false"
    end

    def smtp_address
      value "SMTP_ADDRESS"
    end

    def missing
      { "SMTP_ADDRESS" => smtp_address, "MAILER_FROM_ADDRESS" => from_address, "BASE_URL (or TLS_DOMAIN)" => url_options }
        .select { |_, setting| setting.blank? }.keys
    end

    def base_url
      value "BASE_URL"
    end

    def base_url_options
      uri = URI.parse(base_url)

      if uri.scheme.in?(%w[ http https ]) && uri.host.present?
        { protocol: uri.scheme, host: uri.host, port: uri.port }
      end
    rescue URI::InvalidURIError
      nil
    end

    # Thruster takes a comma-separated list of domains
    def tls_domain_url_options
      if tls_domain = value("TLS_DOMAIN")&.split(",")&.first&.strip.presence
        { protocol: "https", host: tls_domain }
      end
    end

    def value(name)
      @env[name].presence
    end
end
