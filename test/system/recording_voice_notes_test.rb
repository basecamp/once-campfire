require "application_system_test_case"

class RecordingVoiceNotesTest < ApplicationSystemTestCase
  setup do
    sign_in "jz@37signals.com"
    join_room rooms(:designers)
  end

  test "a recorded voice note waits in the composer, then posts as an audio message" do
    assert_no_selector ".composer__recording"

    click_on "Record a voice note"
    assert_selector ".composer__recording-visualizer"
    assert_selector ".composer__recording-duration", text: "0:02", wait: 5
    assert_operator page.evaluate_script("document.querySelector('.composer__recording-visualizer').width"), :>, 0

    click_on "Record a voice note"
    assert_no_selector ".composer__recording"

    within ".composer__filelist" do
      assert_selector ".composer__audio-file .audio-player", count: 1, text: "Voice note"
      assert_button "Play Voice note.m4a"
      assert_button "Remove Voice note.m4a"
    end

    assert_difference -> { rooms(:designers).messages.count }, +1 do
      click_on "send"
      assert_selector ".message .audio-player", text: "Voice note", wait: 10
    end
    assert_no_selector ".composer__audio-file"

    attachment = rooms(:designers).messages.last.attachment
    assert_match %r{\Aaudio/}, attachment.content_type
    assert_operator attachment.byte_size, :>, 0
  end

  test "sending while recording stops the recording and posts it with the message" do
    click_on "Record a voice note"
    assert_selector ".composer__recording-duration", text: "0:01", wait: 5
    fill_in_rich_text_area "message_body", with: "Listen to this"

    assert_difference -> { rooms(:designers).messages.count }, +2 do
      click_on "send"
      assert_message_text "Listen to this"
      assert_selector ".message .audio-player", text: "Voice note", wait: 10
    end

    assert_no_selector ".composer__recording"
    assert_no_selector ".composer__audio-file"
  end

  test "a WebM recording without a duration gets one before it's sent" do
    record_like_firefox file_fixture("voice-note-without-duration.webm")

    click_on "Record a voice note"
    assert_selector ".composer__recording-duration", text: "0:02", wait: 5
    click_on "send"
    assert_selector ".message .audio-player", text: "Voice note.webm", wait: 10

    blob = rooms(:designers).messages.last.attachment.blob
    assert_equal "audio/webm", blob.content_type
    assert_in_delta 2.5, ActiveStorage::Analyzer::VideoAnalyzer.new(blob).metadata[:duration], 1
  end

  private
    # Firefox's MediaRecorder writes WebM without a duration. This one hands back such a file when stopped.
    def record_like_firefox(webm)
      page.execute_script <<~JS, Base64.strict_encode64(webm.binread)
        const webm = Uint8Array.from(atob(arguments[0]), character => character.charCodeAt(0))

        window.MediaRecorder = class {
          static isTypeSupported(type) { return type == "audio/webm" }

          mimeType = "audio/webm;codecs=opus"
          state = "inactive"

          start() { this.state = "recording" }

          stop() {
            this.state = "inactive"
            this.ondataavailable({ data: new Blob([ webm ], { type: this.mimeType }) })
            this.onstop()
          }
        }
      JS
    end
end
