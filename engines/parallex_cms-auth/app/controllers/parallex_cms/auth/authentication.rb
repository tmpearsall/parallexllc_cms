# frozen_string_literal: true

module ParallexCms
  module Auth
    # Reusable outside this engine on purpose: the host app's own ApplicationController
    # (or any other engine that needs to gate a view behind the site operator's login --
    # e.g. a future admin view in commerce/booking) can `include ParallexCms::Auth::Authentication`
    # directly. Same shape as doayni's own hand-built concern, proven there first.
    module Authentication
      extend ActiveSupport::Concern

      included do
        before_action :require_authentication
        helper_method :authenticated?, :current_user
      end

      class_methods do
        def allow_unauthenticated_access(**options)
          skip_before_action :require_authentication, **options
        end

        # Limit a controller to accounts allowed to open one area of the site
        # (:pages, :posts, :commerce, :booking, :try_on, :team). Owners can open all of them.
        def restrict_to(area, **options)
          before_action(**options) { require_area(area) }
        end
      end

      private
        def authenticated?
          resume_session
        end

        def require_authentication
          resume_session || request_authentication
        end

        def current_user
          Current.user
        end

        def require_area(area)
          return if current_user&.can?(area)

          render template: "parallex_cms/auth/forbidden", status: :forbidden, layout: false
        end

        def resume_session
          Current.session ||= find_session_by_cookie
        end

        def find_session_by_cookie
          Session.find_by(id: cookies.signed[:parallex_cms_auth_session_id]) if cookies.signed[:parallex_cms_auth_session_id]
        end

        # Plain paths, not route helpers -- this concern is included by controllers on
        # both sides of the engine boundary (its own, and the host app's), and the
        # install generator always mounts this engine at /admin, so a hardcoded path is
        # simpler and more robust here than guessing which routing proxy applies.
        def request_authentication
          session[:parallex_cms_auth_return_to] = request.url
          redirect_to "/admin/session/new"
        end

        def after_authentication_url
          session.delete(:parallex_cms_auth_return_to) || "/"
        end

        def start_new_session_for(user)
          user.sessions.create!(user_agent: request.user_agent, ip_address: request.remote_ip).tap do |new_session|
            Current.session = new_session
            cookies.signed.permanent[:parallex_cms_auth_session_id] = { value: new_session.id, httponly: true, same_site: :lax }
          end
        end

        def terminate_session
          Current.session.destroy
          cookies.delete(:parallex_cms_auth_session_id)
        end
    end
  end
end
