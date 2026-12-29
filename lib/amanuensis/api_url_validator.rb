# frozen_string_literal: true

module Amanuensis
  # The rule for where API credentials may be sent. Runs when an admin saves
  # amanuensis_api_url, and again in ApiClient on every request, because a
  # value stored before this existed (or set through an environment variable)
  # is never validated on save.
  #
  # This only judges the URL itself. The address its host resolves to is
  # checked at connect time, by FinalDestination::HTTP.
  class ApiUrlValidator
    def self.allowed?(uri)
      return false if uri.hostname.blank?

      uri.scheme == "https" || development_localhost?(uri)
    end

    def self.development_localhost?(uri)
      Rails.env.development? && uri.scheme == "http" && uri.hostname == "localhost"
    end

    def initialize(opts = {})
      @opts = opts
    end

    def valid_value?(value)
      value.blank? || self.class.allowed?(URI.parse(value))
    rescue URI::InvalidURIError
      false
    end

    def error_message
      I18n.t("site_settings.errors.amanuensis_api_url_invalid")
    end
  end
end
