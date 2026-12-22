# frozen_string_literal: true

# Loads the booking engine's real models against an in-memory SQLite database whose tables are built
# from the engine's own migration templates, so a spec fails if a model and its migration drift apart.
# No Rails app is booted.

require "erb"
require "rails"
require "active_record"

engine_root = File.expand_path("../../engines/parallex_cms-booking", __dir__)
$LOAD_PATH.unshift(File.join(engine_root, "lib"))

ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:") unless ActiveRecord::Base.connected?
ActiveRecord::Migration.verbose = false

module ParallexCms
  module Booking; end
end
ParallexCms::Booking.singleton_class.class_eval do
  def mode
    ENV["BOOKING_MODE"].to_s.strip.downcase == "slots" ? "slots" : "requests"
  end
end

templates = File.join(engine_root, "lib/generators/parallex_cms/booking/templates")
Object.class_eval(ERB.new(File.read(File.join(templates, "create_visit_requests.rb.tt"))).result)
CreateParallexCmsBookingVisitRequests.new.up

models = File.join(engine_root, "app/models/parallex_cms/booking")
require File.join(models, "application_record.rb")
require File.join(models, "visit_request.rb")
require File.join(engine_root, "app/services/parallex_cms/booking/owner_notifier.rb")

RSpec.configure do |config|
  config.around do |example|
    ActiveRecord::Base.transaction do
      example.run
      raise ActiveRecord::Rollback
    end
  end
end
