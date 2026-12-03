require "test_helper"

class EmailSettingsTest < ActiveSupport::TestCase
  ONCE = {
    "SMTP_ADDRESS" => "smtp.example.com",
    "SMTP_PORT" => "2525",
    "SMTP_USERNAME" => "campfire",
    "SMTP_PASSWORD" => "secret",
    "MAILER_FROM_ADDRESS" => "Campfire <campfire@example.com>",
    "BASE_URL" => "https://chat.example.com"
  }

  test "on with everything ONCE passes" do
    email = EmailSettings.new(ONCE)

    assert email.enabled?
    assert_not email.incomplete?
    assert_equal "Email is on, sending through smtp.example.com", email.status
    assert_equal "Campfire <campfire@example.com>", email.from_address
    assert_equal({ protocol: "https", host: "chat.example.com", port: 443 }, email.url_options)
    assert_equal({ address: "smtp.example.com", port: "2525", domain: nil, tls: false, openssl_verify_mode: nil,
      user_name: "campfire", password: "secret", authentication: "plain" }, email.smtp_settings)
  end

  test "off without any settings" do
    email = EmailSettings.new({})

    assert_not email.enabled?
    assert_not email.incomplete?
    assert_equal "Email is off because SMTP_ADDRESS isn't set", email.status
  end

  test "off when ONCE passes its email fields blank" do
    email = EmailSettings.new(ONCE.transform_values { "" }.merge("BASE_URL" => "https://chat.example.com"))

    assert_not email.enabled?
    assert_not email.incomplete?
    assert_equal "Email is off because SMTP_ADDRESS isn't set", email.status
  end

  test "off and incomplete when the from address is blank" do
    email = EmailSettings.new(ONCE.merge("MAILER_FROM_ADDRESS" => ""))

    assert_not email.enabled?
    assert email.incomplete?
    assert_equal "Email is off because these aren't set: MAILER_FROM_ADDRESS", email.status
  end

  test "off and incomplete without a public address" do
    email = EmailSettings.new(ONCE.except("BASE_URL", "MAILER_FROM_ADDRESS"))

    assert_not email.enabled?
    assert email.incomplete?
    assert_equal "Email is off because these aren't set: MAILER_FROM_ADDRESS and BASE_URL (or TLS_DOMAIN)", email.status
  end

  test "off when SMTP_ENABLED is false" do
    email = EmailSettings.new(ONCE.merge("SMTP_ENABLED" => "false"))

    assert_not email.enabled?
    assert_not email.incomplete?
    assert_equal "Email is off because SMTP_ENABLED is false", email.status
  end

  test "off and incomplete when BASE_URL isn't a full address" do
    [ "chat.example.com", "chat.example.com:3000", "https://chat example.com", "ftp://chat.example.com" ].each do |base_url|
      email = EmailSettings.new(ONCE.merge("BASE_URL" => base_url, "TLS_DOMAIN" => "chat.example.com"))

      assert_not email.enabled?, base_url
      assert email.incomplete?, base_url
      assert_equal "Email is off because BASE_URL isn't a full address like https://chat.example.com", email.status, base_url
    end
  end

  test "links keep a port from BASE_URL" do
    email = EmailSettings.new(ONCE.merge("BASE_URL" => "http://chat.example.com:8080"))

    assert_equal({ protocol: "http", host: "chat.example.com", port: 8080 }, email.url_options)
  end

  test "links use the first TLS_DOMAIN without BASE_URL" do
    email = EmailSettings.new(ONCE.except("BASE_URL").merge("TLS_DOMAIN" => "chat.example.com, campfire.example.com"))

    assert email.enabled?
    assert_equal({ protocol: "https", host: "chat.example.com" }, email.url_options)
  end

  test "no login for a server without a username" do
    email = EmailSettings.new(ONCE.merge("SMTP_USERNAME" => "", "SMTP_PASSWORD" => "", "SMTP_PORT" => ""))

    assert_equal({ address: "smtp.example.com", port: 587, domain: nil, tls: false, openssl_verify_mode: nil }, email.smtp_settings)
  end
end
