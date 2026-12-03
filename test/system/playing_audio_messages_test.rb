require "application_system_test_case"

class PlayingAudioMessagesTest < ApplicationSystemTestCase
  setup do
    sign_in "jz@37signals.com"
  end

  test "an audio message plays and pauses in the page's audio player" do
    message = rooms(:designers).messages.create_with_attachment! creator: users(:jason), client_message_id: "tone",
      attachment: Rack::Test::UploadedFile.new(file_fixture("tone.mp3"), "audio/mpeg")

    join_room rooms(:designers)

    within "##{dom_id(message)} .audio-player" do
      assert_no_selector "audio[controls]", visible: :all
      assert_text "tone.mp3"
      assert_text "0:02"
      assert_link "Download tone.mp3", href: /#{Regexp.escape(rails_blob_path(message.attachment))}\?disposition=attachment\z/

      find("input[type=range]").set(1)
      assert_text "0:01"

      click_on "Play tone.mp3"
      click_on "Pause tone.mp3"
      assert_button "Play tone.mp3"
    end
  end
end
