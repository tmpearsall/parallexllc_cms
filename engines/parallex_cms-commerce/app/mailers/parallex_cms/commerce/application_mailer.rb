# frozen_string_literal: true

module ParallexCms
  module Commerce
    # Plain-text mail to the shop owner. No layout: these are notes to one person, not a newsletter.
    class ApplicationMailer < ActionMailer::Base
      layout false
    end
  end
end
