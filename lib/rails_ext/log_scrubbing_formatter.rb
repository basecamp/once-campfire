# Bot requests carry the bot key as a URL path segment (/rooms/:room_id/:bot_key/...), and
# password reset and sign-in links carry their token as one (/session/password_resets/:token).
# config.filter_parameters redacts query and form parameters but never path segments,
# so they would otherwise be written verbatim to the request log. Redact them wherever
# they appear in a formatted log line.
class LogScrubbingFormatter < ::Logger::Formatter
  BOT_KEY_IN_PATH = %r{(/rooms/\d+/)\d+-[A-Za-z0-9]+}
  SESSION_TOKEN_IN_PATH = %r{(/session/(?:password_resets|transfers)/)[^/?#"\s]+--[^/?#"\s]+}

  def call(severity, time, progname, message)
    scrub(super)
  end

  private
    def scrub(line)
      line.gsub(BOT_KEY_IN_PATH, '\1[FILTERED]').gsub(SESSION_TOKEN_IN_PATH, '\1[FILTERED]')
    end
end
