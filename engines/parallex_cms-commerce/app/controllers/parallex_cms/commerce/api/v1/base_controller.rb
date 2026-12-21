# frozen_string_literal: true

module ParallexCms
  module Commerce
    module Api
      module V1
        # JSON for outside services, behind a key the super admin makes. Not a browser screen: no
        # cookies, no forms. Every request is `Authorization: Bearer pcms_...`.
        class BaseController < ActionController::API
          rate_limit to: 120, within: 1.minute, with: -> { render json: { error: "Too many requests. Wait a minute." }, status: :too_many_requests }

          before_action :authenticate_key

          rescue_from ActiveRecord::RecordNotFound do
            render json: { error: "Not found." }, status: :not_found
          end

          private

          def authenticate_key
            scheme, token = request.authorization.to_s.split(" ", 2)
            @api_key = ApiKey.authenticate(token) if scheme.to_s.casecmp?("bearer")
            return render(json: { error: "A valid API key is needed." }, status: :unauthorized) unless @api_key

            @api_key.touch_used!
          end

          def require_write
            return if @api_key.can_write?

            render json: { error: "This key can only read." }, status: :forbidden
          end
        end
      end
    end
  end
end
