Rails.autoloaders.main.on_load("ActiveStorage::Representations::BaseController") do |controller|
  controller.prepend ActiveStorageProcessedRepresentations
end
