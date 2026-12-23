# frozen_string_literal: true

require "cgi"
require "securerandom"
require "uri"

module ParallexCms
  # The site builder as a page you fill in, for people who would rather not type commands. It only
  # builds a SiteSpec with ParallexCms::Builder, so it checks the same rules and makes the same
  # site as the command line. No gems beyond Ruby itself: see LocalServer for the web part.
  #
  # `call` takes a method, a path and form values, and returns [status, headers, body]. Nothing
  # here touches a socket, so it is tested directly.
  class LocalApp
    PRESETS = {
      "shop" => { label: "Online shop", note: "Sell products, take card payments, ship orders. Includes a blog and pages.",
                  engines: %w[auth pages posts commerce] },
      "pages" => { label: "Pages and blog", note: "A website with a blog and ordinary pages. Nothing for sale.",
                   engines: %w[auth pages posts] },
      "bookings" => { label: "Appointments", note: "People book times with you. Includes pages.",
                      engines: %w[auth pages booking] },
      "simple" => { label: "Just pages", note: "A small site you edit yourself.", engines: %w[auth pages] }
    }.freeze

    FEATURE_NOTES = {
      "auth" => "Sign-in for you and your team (needed by the ones below)",
      "pages" => "Pages you edit yourself: home, about, contact",
      "posts" => "A blog, with an ideas inbox and posting reminders",
      "commerce" => "A shop: products, card payments, shipping, discount codes, refunds",
      "booking" => "Appointments people can book",
      "try-on" => "Virtual try-on for photos (needs a Gemini key you add later)"
    }.freeze

    Job = Struct.new(:id, :spec, :log, :state, :result, keyword_init: true)

    attr_reader :token

    def initialize(default_path: File.join(Dir.home, "parallex_sites"), builder: ParallexCms::Builder)
      @default_path = default_path
      @builder = builder
      @token = SecureRandom.hex(16)
      @jobs = {}
      @lock = Mutex.new
    end

    def call(method, path, params = {})
      case [method, path]
      in ["GET", "/"] then page(form_html(preset_values(params["preset"])))
      in ["POST", "/build"] then build(params)
      in ["GET", %r{\A/job/([0-9a-f]{12})\z}] then job_page(Regexp.last_match(1))
      in ["GET", "/style.css"] then [200, { "content-type" => "text/css" }, CSS]
      else [404, { "content-type" => "text/html; charset=utf-8" }, layout("Not found", "<p>That page is not here. <a href=\"/\">Start again</a>.</p>")]
      end
    end

    # Runs a build in the background. Returns the job; tests can pass wait: true.
    def start(spec, wait: false)
      job = Job.new(id: SecureRandom.hex(6), spec: spec, log: [], state: :running, result: nil)
      @lock.synchronize { @jobs[job.id] = job }
      thread = Thread.new do
        result = @builder.new(spec).call { |line| @lock.synchronize { job.log << line } }
        @lock.synchronize { job.result = result; job.state = result.ok? ? :done : :failed }
      rescue StandardError => e
        @lock.synchronize do
          job.result = ParallexCms::Builder::Result.new(ok: false, app_path: nil, log: [], errors: ["Something went wrong: #{e.class}."])
          job.state = :failed
        end
      end
      thread.join if wait
      job
    end

    private

    def h(text) = CGI.escapeHTML(text.to_s)

    def build(params)
      return [403, { "content-type" => "text/html; charset=utf-8" }, layout("Not allowed", "<p>That form has expired. <a href=\"/\">Start again</a>.</p>")] unless
        secure_equal?(params["token"].to_s, @token)

      spec = ParallexCms::SiteSpec.new(
        name: params["name"], domain: params["domain"], host: params["host"], database: params["database"],
        engines: Array(params["engines"]), admin_email: params["admin_email"], palette: params["palette"],
        path: params["path"].to_s.strip.empty? ? @default_path : params["path"],
        customer_accounts: params["customer_accounts"] == "1", coming_soon: params["coming_soon"] == "1"
      )
      problems = spec.errors
      return page(form_html(params, problems)) if problems.any?

      job = start(spec)
      [303, { "location" => "/job/#{job.id}" }, ""]
    end

    def job_page(id)
      job = @lock.synchronize { @jobs[id] }
      return [404, { "content-type" => "text/html; charset=utf-8" }, layout("Not found", "<p>No such build. <a href=\"/\">Start again</a>.</p>")] unless job

      state, log, result = @lock.synchronize { [job.state, job.log.last(200).dup, job.result] }
      body = +"<h1>#{h(job.spec.name)}</h1>"
      case state
      when :running
        body << "<p class=\"big\">Building your site. This takes a few minutes. Keep this page open.</p>"
      when :done
        body << "<p class=\"big good\">Your site is built.</p>#{next_steps(job.spec)}"
      else
        body << "<p class=\"big bad\">The build stopped.</p><ul>#{result.errors.map { |e| "<li>#{h(e)}</li>" }.join}</ul><p>The last lines below say why. <a href=\"/\">Try again</a>.</p>"
      end
      body << "<details#{state == :running ? ' open' : ''}><summary>What is happening</summary><pre>#{h(log.join("\n"))}</pre></details>"
      refresh = state == :running ? "<meta http-equiv=\"refresh\" content=\"2\">" : ""
      page(layout("Building #{job.spec.name}", body, head: refresh))
    end

    def next_steps(spec)
      <<~HTML
        <p>It is in this folder:</p>
        <p><code>#{h(spec.app_path)}</code></p>
        <p>To look at it on your own computer, open a terminal and type:</p>
        <pre>cd #{h(spec.app_path)}
bin/rails db:prepare
bin/rails server</pre>
        <p>Then visit <code>http://localhost:3000</code>.#{spec.engines.include?('auth') ? ' Sign in at <code>/admin/session</code> with the email you gave; set its password with "Forgot password".' : ''}</p>
        <p>The README in that folder says how to put it on the internet. Nothing has been published, and no money has been spent.</p>
      HTML
    end

    def preset_values(key)
      preset = PRESETS[key.to_s]
      base = { "host" => "render", "database" => "sqlite3", "engines" => %w[auth pages], "path" => @default_path }
      preset ? base.merge("engines" => preset[:engines], "preset" => key) : base
    end

    def form_html(values, problems = [])
      values = preset_values(nil).merge(values.to_h)
      engines = Array(values["engines"])
      out = +"<h1>Build a website</h1>"
      out << "<p class=\"big\">Answer a few questions. You can change nearly everything later.</p>"
      out << "<p><strong>Start from:</strong> " + PRESETS.map { |key, p| "<a class=\"chip\" href=\"/?preset=#{key}\">#{h(p[:label])}</a>" }.join(" ") + "</p>"
      if (p = PRESETS[values["preset"]]) then out << "<p>#{h(p[:note])}</p>" end
      if problems.any?
        out << "<div class=\"problems\" role=\"alert\"><p><strong>Please fix this first:</strong></p><ul>#{problems.map { |e| "<li>#{h(e)}</li>" }.join}</ul></div>"
      end
      out << "<form method=\"post\" action=\"/build\"><input type=\"hidden\" name=\"token\" value=\"#{h(@token)}\">"
      out << field("name", "Site name", "Lowercase letters, numbers and underscores, like my_site. It becomes the folder name.", values["name"])
      out << field("domain", "Web address", "The address people will type, like mysite.com.", values["domain"])
      out << "<fieldset><legend>What should it do?</legend>"
      ParallexCms::ENGINES.each_key do |name|
        out << "<label class=\"row\"><input type=\"checkbox\" name=\"engines[]\" value=\"#{h(name)}\"#{engines.include?(name) ? ' checked' : ''}> <span><strong>#{h(name)}</strong> #{h(FEATURE_NOTES[name])}</span></label>"
      end
      out << "</fieldset><fieldset><legend>Where will it run?</legend>"
      ParallexCms::Hosts::NAMES.each do |name|
        out << "<label class=\"row\"><input type=\"radio\" name=\"host\" value=\"#{h(name)}\"#{values['host'] == name ? ' checked' : ''}> <span>#{h(ParallexCms::Hosts::LABELS.fetch(name))}</span></label>"
      end
      out << "</fieldset><fieldset><legend>Which database?</legend>"
      ParallexCms::Databases::NAMES.each do |name|
        out << "<label class=\"row\"><input type=\"radio\" name=\"database\" value=\"#{h(name)}\"#{ParallexCms::Databases.normalize(values['database']) == name ? ' checked' : ''}> <span>#{h(ParallexCms::Databases::LABELS.fetch(name))}</span></label>"
      end
      out << "<p class=\"hint\">For PostgreSQL or MySQL you give the finished site one setting, DATABASE_URL, such as postgres://user:password@host:5432/name. It is never saved in a file. The site builds its own tables the first time it starts.</p>" 
      out << "</fieldset>"
      out << field("admin_email", "Your email (the owner's sign-in)", "Optional. Needed to sign in to the editing screens.", values["admin_email"])
      out << field("palette", "Main color", "Optional. Like #4169ff. The site gets a matching set of colors.", values["palette"])
      out << field("path", "Make it in this folder", "A new folder named after the site goes inside.", values["path"])
      out << "<label class=\"row\"><input type=\"checkbox\" name=\"customer_accounts\" value=\"1\"#{values['customer_accounts'] == '1' ? ' checked' : ''}> <span>Let shoppers make an account (needs the shop)</span></label>"
      out << "<label class=\"row\"><input type=\"checkbox\" name=\"coming_soon\" value=\"1\"#{values['coming_soon'] == '1' ? ' checked' : ''}> <span>Start with a \"coming soon\" page (needs pages)</span></label>"
      out << "<p><button type=\"submit\">Build my site</button></p></form>"
      layout("Build a website", out)
    end

    def field(name, label, hint, value)
      "<label for=\"f_#{name}\">#{h(label)}</label><p class=\"hint\" id=\"h_#{name}\">#{h(hint)}</p>" \
        "<input id=\"f_#{name}\" name=\"#{name}\" type=\"text\" value=\"#{h(value)}\" aria-describedby=\"h_#{name}\" autocomplete=\"off\">"
    end

    def page(html)
      html = layout("Build a website", html) unless html.start_with?("<!doctype")
      [200, { "content-type" => "text/html; charset=utf-8" }, html]
    end

    def layout(title, body, head: "")
      "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">" \
        "<title>#{h(title)}</title><link rel=\"stylesheet\" href=\"/style.css\">#{head}</head><body><main>#{body}</main></body></html>"
    end

    def secure_equal?(a, b)
      a.bytesize == b.bytesize && a.bytes.zip(b.bytes).reduce(0) { |acc, (x, y)| acc | (x ^ y) }.zero?
    end

    CSS = <<~CSS
      body{font:20px/1.55 system-ui,sans-serif;color:#111;background:#fff;margin:0}
      main{max-width:44rem;margin:0 auto;padding:1.5rem 1rem 4rem}
      h1{font-size:2rem}.big{font-size:1.25rem}.good{color:#0b5a1e}.bad,.problems{color:#8a0000}
      .problems{border:2px solid #8a0000;padding:.5rem 1rem;margin:1rem 0}
      label{display:block;font-weight:700;margin-top:1.2rem}label.row{font-weight:400;display:flex;gap:.6rem;align-items:flex-start;margin-top:.7rem}
      .hint{margin:.1rem 0 .3rem;color:#333;font-size:.9rem}
      input[type=text]{width:100%;box-sizing:border-box;font:inherit;padding:.6rem;border:2px solid #444;border-radius:6px}
      input[type=checkbox],input[type=radio]{width:1.4rem;height:1.4rem;margin-top:.25rem}
      fieldset{border:2px solid #ccc;margin:1.5rem 0;padding:.5rem 1rem 1rem}legend{font-weight:700;padding:0 .4rem}
      button{font:inherit;font-weight:700;padding:.8rem 1.6rem;background:#0b3d91;color:#fff;border:0;border-radius:8px;cursor:pointer}
      button:focus,input:focus,a:focus{outline:3px solid #f5a300;outline-offset:2px}
      .chip{display:inline-block;border:2px solid #0b3d91;border-radius:2rem;padding:.2rem .9rem;margin:.2rem;color:#0b3d91;text-decoration:none;font-weight:700}
      pre,code{background:#f3f3f3;border-radius:4px}pre{padding:.8rem;overflow:auto;font-size:.85rem}code{padding:.1rem .3rem}
      a{color:#0b3d91}
    CSS
  end
end
