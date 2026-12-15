require "test_helper"

class ContainerDurationAudioAnalyzerTest < ActiveSupport::TestCase
  test "a WebM's duration comes from its container, which is the only place WebM keeps it" do
    blob = ActiveStorage::Blob.create_and_upload! io: file_fixture("voice-note.webm").open, filename: "voice-note.webm", content_type: "audio/webm"
    blob.analyze

    assert_in_delta 2.0, blob.metadata[:duration], 0.1
  end

  test "a duration on the audio stream is still read from there" do
    blob = ActiveStorage::Blob.create_and_upload! io: file_fixture("tone.mp3").open, filename: "tone.mp3", content_type: "audio/mpeg"
    blob.analyze

    assert_in_delta 2.0, blob.metadata[:duration], 0.1
  end
end
