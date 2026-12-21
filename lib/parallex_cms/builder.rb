# frozen_string_literal: true

require "open3"
require "rbconfig"

module ParallexCms
  # Builds a site from a SiteSpec by running the same `parallex_cms new` command a person would
  # type, and hands each line of its output to a block as it appears. A screen can show that as a
  # live log. Nothing here knows about screens, accounts or hosting, so the local app and a
  # hosted builder can both sit on it.
  class Builder
    EXE = File.expand_path("../../exe/parallex_cms", __dir__)
    LIB = File.expand_path("..", __dir__)

    Result = Struct.new(:ok, :app_path, :log, :errors, keyword_init: true) do
      alias_method :ok?, :ok
    end

    def initialize(spec)
      @spec = spec
    end

    def call(&on_line)
      problems = @spec.errors
      return Result.new(ok: false, app_path: nil, log: [], errors: problems) if problems.any?

      if File.exist?(@spec.app_path)
        return Result.new(ok: false, app_path: @spec.app_path, log: [],
          errors: ["A folder named #{@spec.name} already exists in #{File.expand_path(@spec.path)}. Pick another name or folder."])
      end

      log = []
      status = without_our_bundle { run_build(log, on_line) }

      if status.success?
        Result.new(ok: true, app_path: @spec.app_path, log: log, errors: [])
      else
        Result.new(ok: false, app_path: @spec.app_path, log: log,
          errors: ["The build stopped before it finished. The last lines of the log say why."])
      end
    end

    private

    def run_build(log, on_line)
      status = nil
      Open3.popen2e(RbConfig.ruby, "-I", LIB, EXE, *@spec.to_argv) do |stdin, out, wait|
        stdin.close
        out.each_line do |line|
          line = line.chomp
          log << line
          on_line&.call(line)
        end
        status = wait.value
      end
      status
    end

    # The new app must not inherit this program's bundle: its own commands would then fail to find
    # their gems (seen when the builder runs under bundle exec).
    def without_our_bundle(&block)
      defined?(Bundler) ? Bundler.with_unbundled_env(&block) : block.call
    end
  end
end
