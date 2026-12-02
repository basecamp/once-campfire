require "application_system_test_case"

class ContrastThemesTest < ApplicationSystemTestCase
  # WCAG contrast between what is drawn on a control (its icon, redrawn off-screen with the icon's computed filter, or a
  # switch's knob) and the computed background behind it. Computed styles don't show a forced-colors backplate.
  CONTRAST = <<~JS
    const rgb = color => {
      const context = Object.assign(document.createElement("canvas"), { width: 1, height: 1 }).getContext("2d")
      context.fillStyle = color
      context.fillRect(0, 0, 1, 1)
      return context.getImageData(0, 0, 1, 1).data
    }
    const background = (element, pseudo = null) => {
      for (let el = element; el; el = el.parentElement, pseudo = null) {
        const color = rgb(getComputedStyle(el, pseudo).backgroundColor)
        if (color[3] > 0) return color
      }
      return rgb("white")
    }
    const luminance = color => [ 0.2126, 0.7152, 0.0722 ].reduce((sum, weight, i) => {
      const v = color[i] / 255
      return sum + weight * (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4)
    }, 0)
    const contrast = (a, b) => {
      const [ lighter, darker ] = [ luminance(a), luminance(b) ].sort((x, y) => y - x)
      return (lighter + 0.05) / (darker + 0.05)
    }
    const drawnOn = control => {
      const img = control.querySelector("img")
      if (!img) return background(control, "::before")

      const context = Object.assign(document.createElement("canvas"), { width: 32, height: 32 }).getContext("2d")
      context.filter = getComputedStyle(img).filter
      context.drawImage(img, 0, 0, 32, 32)
      const pixels = context.getImageData(0, 0, 32, 32).data
      const sum = [ 0, 0, 0 ]
      let opaque = 0
      for (let i = 0; i < pixels.length; i += 4) {
        if (pixels[i + 3] > 200) { sum[0] += pixels[i]; sum[1] += pixels[i + 1]; sum[2] += pixels[i + 2]; opaque++ }
      }
      if (!img.complete || !opaque) throw new Error(`icon not drawn: ${img.src}`)
      return sum.map(total => total / opaque)
    }
  JS

  setup do
    sign_in "david@37signals.com"
  end

  teardown do
    page.driver.browser.execute_cdp "Emulation.setEmulatedMedia", features: []
  end

  test "filled buttons, switches and flashes stay visible with forced colors" do
    %w[ dark light ].each do |scheme|
      force_colors scheme

      visit room_url(rooms(:designers))
      assert_stands_out find(:button, "Send Message"), scheme

      visit edit_account_url
      assert_stands_out find(:button, "Save changes"), scheme
      assert_stands_out find("label[for='#{dom_id(users(:jason), :role)}']:has(input:checked)"), scheme
      assert_stands_out find(:button, "Delete Jason"), scheme

      switch = find(".switch__input:not(:checked) + .switch__btn")
      assert_stands_out switch, scheme
      assert_focus_shows switch, scheme

      # With reduced motion, as these tests run, the flash goes as soon as it appears; without, it fades over 3 seconds
      force_colors scheme, motion: "no-preference"
      click_on "Save changes"
      assert_stands_out find(".flash__inner", visible: :all), scheme # it fades in from transparent
      force_colors scheme

      visit new_rooms_open_url
      assert_stands_out find(".switch__input:checked + .switch__btn"), scheme
    end
  end

  private
    def force_colors(scheme, motion: "reduce")
      page.driver.browser.execute_cdp "Emulation.setEmulatedMedia", features: [
        { name: "forced-colors", value: "active" },
        { name: "prefers-color-scheme", value: scheme },
        { name: "prefers-reduced-motion", value: motion }
      ]
    end

    def assert_stands_out(control, scheme)
      ratio = page.evaluate_script("(control => { #{CONTRAST}; return contrast(drawnOn(control), background(control)) })(arguments[0])", control)
      assert_operator ratio, :>=, 3, "#{control[:class]} blends into its background with forced colors, #{scheme} scheme"
    end

    def assert_focus_shows(switch, scheme)
      ratio = page.evaluate_script(<<~JS, switch)
        (track => {
          #{CONTRAST}
          track.closest(".switch").querySelector(".switch__input").focus()
          const style = getComputedStyle(track)
          if (style.outlineStyle == "none") return 0
          return contrast(rgb(style.outlineColor), background(track.closest(".switch").parentElement))
        })(arguments[0])
      JS
      assert_operator ratio, :>=, 3, "a focused switch shows no outline with forced colors, #{scheme} scheme"
    end
end
