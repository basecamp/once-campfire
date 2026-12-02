require "application_system_test_case"

class SubtleContrastTest < ApplicationSystemTestCase
  # WCAG contrast measured on computed styles: text is its color faded by its own and its ancestors' opacity, a
  # background is every translucent layer behind an element composited down to the first opaque one.
  CONTRAST = <<~JS
    const rgb = color => {
      const context = Object.assign(document.createElement("canvas"), { width: 1, height: 1 }).getContext("2d")
      context.fillStyle = "#010203"
      context.fillStyle = color
      if (context.fillStyle == "#010203") throw new Error(`can't read the color "${color}"`)
      context.fillRect(0, 0, 1, 1)
      const [ r, g, b, a ] = context.getImageData(0, 0, 1, 1).data
      return [ r, g, b, a / 255 ]
    }
    const background = (element, pseudo = null) => {
      const layers = []
      for (let el = element; el; el = el.parentElement, pseudo = null) {
        const color = rgb(getComputedStyle(el, pseudo).backgroundColor)
        if (color[3] > 0) layers.unshift(color)
        if (color[3] == 1) break
      }
      return layers.reduce((under, layer) => under.map((v, i) => layer[i] * layer[3] + v * (1 - layer[3])), [ 255, 255, 255 ])
    }
    const luminance = color => [ 0.2126, 0.7152, 0.0722 ].reduce((sum, weight, i) => {
      const v = color[i] / 255
      return sum + weight * (v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4)
    }, 0)
    const contrast = (a, b) => {
      const [ lighter, darker ] = [ luminance(a), luminance(b) ].sort((x, y) => y - x)
      return (lighter + 0.05) / (darker + 0.05)
    }
    const measures = {
      text: element => {
        const color = rgb(getComputedStyle(element).color), back = background(element)
        let alpha = color[3]
        for (let el = element; el; el = el.parentElement) alpha *= parseFloat(getComputedStyle(el).opacity)
        return contrast(color.map((v, i) => v * alpha + back[i] * (1 - alpha)), back)
      },
      knob: track => contrast(background(track, "::before"), background(track)),
      hoveredKnob: track => {
        const brightness = parseFloat((getComputedStyle(track).filter.match(/brightness\\(([\\d.]+)\\)/) || [ 0, 1 ])[1])
        const lit = color => color.map(v => Math.min(255, v * brightness))
        return contrast(lit(background(track, "::before")), lit(background(track)))
      },
      track: track => contrast(background(track), background(track.closest(".switch").parentElement)),
      onOff: track => contrast(background(track), rgb(getComputedStyle(document.documentElement).getPropertyValue("--color-text"))),
      focusedBorder: field => {
        field.querySelector("input[type=text]").focus()
        return contrast(rgb(getComputedStyle(field).borderTopColor), background(field.parentElement))
      }
    }
  JS

  setup do
    sign_in "david@37signals.com"
  end

  teardown do
    page.driver.browser.execute_cdp "Emulation.setEmulatedMedia", features: []
  end

  # WCAG AA: 4.5:1 for small text (1.4.3), 3:1 for controls and their states (1.4.11). With more contrast: 7:1 for
  # text (AAA, 1.4.6), and our own 4.5:1 for a switch's knob, since WCAG asks nothing more of controls.
  test "subtle text and switches meet WCAG AA, and go further when more contrast is asked for" do
    failures = []

    [ [ "no-preference", 4.5, 3 ], [ "more", 7, 4.5 ] ].each do |contrast, text_minimum, knob_minimum|
      %w[ light dark ].each do |scheme|
        emulate scheme, contrast
        check = ->(measure, element, minimum, what) do
          ratio = page.evaluate_script("(element => { #{CONTRAST}; return measures.#{measure}(element) })(arguments[0])", element)
          failures << "#{what}, #{scheme}, #{contrast} contrast: #{ratio.round(2)}:1, under #{minimum}:1" if ratio < minimum
        end

        visit room_url(rooms(:designers))
        check.(:text, find(".message__permalink time", match: :first), text_minimum, "timestamp")

        visit edit_account_url
        check.(:text, find(".txt-subtle", text: "version"), text_minimum, "version line")
        check.(:text, find(".version-badge"), text_minimum, "version number")
        switch = find(".switch__input:not(:checked) + .switch__btn")
        check.(:knob, switch, knob_minimum, "switch knob on its track")
        hover_without_a_mouse switch
        check.(:hoveredKnob, switch, 3, "switch knob on its track, hovered")
        page.driver.browser.action.move_to_location(0, 0).perform
        check.(:track, switch, 3, "switch track on its panel")
        check.(:onOff, switch, 3, "switch off against on")

        visit new_rooms_direct_url
        check.(:text, find("span", text: "Type names to ping someone"), text_minimum, "ping hint")
        check.(:focusedBorder, find(".input--actor"), 3, "focused ping field border") if contrast == "more"
      end
    end

    assert_empty failures, "\n" + failures.join("\n")
  end

  private
    # Headless Chrome reports no pointer that can hover, so `@media (any-hover: hover)` rules never apply here, and CDP
    # can't emulate one. Open those rules to every device, then hover for real.
    def hover_without_a_mouse(element)
      page.execute_script(<<~JS)
        const open = rules => {
          for (const rule of rules) {
            if (rule.media && rule.media.mediaText.includes("any-hover")) rule.media.mediaText = "all"
            if (rule.cssRules) open(rule.cssRules)
          }
        }
        for (const sheet of document.styleSheets) open(sheet.cssRules)
      JS
      element.hover
    end

    def emulate(scheme, contrast)
      page.driver.browser.execute_cdp "Emulation.setEmulatedMedia", features: [
        { name: "prefers-color-scheme", value: scheme }, { name: "prefers-contrast", value: contrast } ]
    end
end
