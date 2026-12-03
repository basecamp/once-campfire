require "application_system_test_case"

class CustomStylesTest < ApplicationSystemTestCase
  test "custom styles apply to the page, and markup in them never reaches it" do
    accounts(:signal).update! custom_styles: %(body { outline-color: rgb(1, 2, 3); } </style><h1 id="injected">Injected</h1>)

    sign_in "jz@37signals.com"

    assert_equal "rgb(1, 2, 3)", evaluate_script("getComputedStyle(document.body).outlineColor")
    assert_no_selector "#injected"
  end
end
