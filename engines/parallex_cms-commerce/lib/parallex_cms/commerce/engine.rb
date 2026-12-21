# frozen_string_literal: true

module ParallexCms
  module Commerce
    # isolate_namespace keeps this engine's routes/helpers/models under the
    # ParallexCms::Commerce:: namespace and (via table_name_prefix below) its own
    # parallex_cms_commerce_* tables.
    class Engine < ::Rails::Engine
      isolate_namespace ParallexCms::Commerce

      config.generators do |g|
        g.test_framework :rspec
      end

      # Mail is set up from environment variables (see MailSetup), so a shop installed before this
      # existed gets it on its next deploy, with nothing to regenerate.
      initializer "parallex_cms_commerce.mail" do
        ActiveSupport.on_load(:action_mailer) { ParallexCms::Commerce::MailSetup.apply(self) }
      end
    end
  end
end
