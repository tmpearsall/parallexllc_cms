# frozen_string_literal: true

module ParallexCms
  module Auth
    class ApplicationController < ActionController::Base
      # Isolated engine controllers do NOT automatically inherit the host app's
      # layouts/application -- verified empirically this session (try-on, booking,
      # commerce all hit this). Declared explicitly from the start here.
      layout "application"
      protect_from_forgery with: :exception

      # This engine's own controllers (sign-in, password reset) must always be reachable
      # -- you can't log in if reaching the login page itself required being logged in.
      # Nothing else lives in this engine; whatever the host app or another engine wants
      # to gate behind the operator's login includes Authentication itself, directly.
      include Authentication
      allow_unauthenticated_access
    end
  end
end
