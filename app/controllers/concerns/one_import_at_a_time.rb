module OneImportAtATime
  private
    def ensure_no_import_running
      if import = Import.running.last
        redirect_to account_import_url(import)
      end
    end
end
