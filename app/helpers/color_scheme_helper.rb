module ColorSchemeHelper
  COLOR_SCHEMES = {
    "light" => { icon: "sun.svg", label: "Always light" },
    "dark" => { icon: "moon.svg", label: "Always dark" },
    "auto" => { icon: "laptop.svg", label: "Same as device" }
  }

  def color_scheme
    cookies[:color_scheme].presence_in(%w[ light dark ])
  end

  def theme_color_media(scheme)
    if color_scheme.nil?
      "(prefers-color-scheme: #{scheme})"
    elsif color_scheme == scheme
      "all"
    else
      "not all"
    end
  end
end
