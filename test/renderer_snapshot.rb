# frozen_string_literal: true

# Test the limit of a boot snapshot without using any application data.
require "action_controller"
require "action_view"
require "tmpdir"
class ParcelsController < ActionController::Base
  rescue_from ArgumentError do
    respond_to do |format|
      format.html { render plain: "bad", status: :bad_request }
      format.json { render json: {error: "bad"}, status: :bad_request }
    end
  end

  def show
    case request.get_header("shop.replace")
    when "disable"
      self._renderers = Set.new.freeze
    when "replace"
      ActionController::Renderers.add(:json) do |data, options|
        render_to_string template: "parcels/show", formats: [:html]
      end
    end
    request.variant = :phone
    raise ArgumentError
  end
end

Dir.mktmpdir do |root|
  Dir.mkdir("#{root}/parcels")
  File.write("#{root}/parcels/show.json.erb", "fallback")
  File.write("#{root}/parcels/show.html.erb", "reached shop template")
  ParcelsController.prepend_view_path(root)
  key = :_render_with_renderer_json
  original = ParcelsController.instance_method(key)
  expected = { "keep" => [%q({"error":"bad"}), true], "disable" => ["fallback", true], "replace" => ["reached shop template", false] }
  expected.each do |replace, pair|
    env = Rack::MockRequest.env_for("/", "HTTP_ACCEPT"=>"application/json", "shop.replace"=>replace)
    status, _, body = ParcelsController.action(:show).call(env)
    result = +""
    body.each { result << _1 }
    raise replace unless status == 400 && [result, ParcelsController.instance_method(key) == original] == pair
    puts replace
  end
ensure
  ActionController::Renderers.define_method(key, original)
end
