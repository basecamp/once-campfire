# Rails' audio analyzer reads the duration from the audio stream, but WebM and Matroska keep it on the container, so
# a WebM voice note was stored without one. Fall back to the container's duration, as Rails' video analyzer does.
class ContainerDurationAudioAnalyzer < ActiveStorage::Analyzer::AudioAnalyzer
  private
    def duration
      super || container_duration
    end

    def container_duration
      if duration = probe.dig("format", "duration")
        Float(duration)
      end
    end
end
