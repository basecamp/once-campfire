require "application_system_test_case"

class RetryingImagesTest < ApplicationSystemTestCase
  setup do
    sign_in "jz@37signals.com"
    join_room rooms(:designers)
  end

  test "a message's picture that fails to load is asked for again at a new address" do
    page.execute_script(<<~JS)
      const image = document.createElement("img")
      image.className = "message__attachment"
      image.id = "failing-picture"
      image.src = "/rails/active_storage/representations/redirect/missing/missing/picture.png"
      document.querySelector(".message .message__body").append(image)
    JS

    assert_selector "img#failing-picture[src*='picture.png?retry=']", visible: :all, wait: 10
  end

  test "other pictures that fail to load are left alone" do
    page.execute_script(<<~JS)
      const image = document.createElement("img")
      image.id = "failing-picture"
      image.src = "/rails/active_storage/representations/redirect/missing/missing/picture.png"
      document.querySelector(".message .message__body").append(image)
    JS

    sleep 3
    assert_no_selector "img#failing-picture[data-retries]", visible: :all
  end
end
