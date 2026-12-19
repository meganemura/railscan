# Synthetic differential test, including swapped and repeated receivers.
require_relative "router"
require_relative "tail"
forms = ["if enabled", "unless enabled", ""]
forms.product(%w[first second], %w[first second]).each do |guard, yes, no|
  text = Router::SOURCE.sub("if enabled", guard).sub("forward(first,", "forward(#{yes},")
               .sub("forward(second,", "forward(#{no},")
  proof = Flow::Tail.new(text, :known_hash).analyze
  scope = Module.new
  scope.module_eval(text)
  router = scope::PermitRouter.new
  proof.fetch(:paths).each do |path|
    args = path[:bits].each_with_index.map do |bit, i|
      if bit
        obj = Object.new
        obj.define_singleton_method(:known_hash) { i }
        obj
      else
        nil
      end
    end
    begin
      actual = router.start(*args)
      raise unless actual == path[:parameter]
    rescue NoMethodError => e
      raise unless e.name == :known_hash && path[:send] && !args.fetch(path[:parameter])
    end
  end
end
["controller.known_hash; forward(controller,enabled)", "controller.known_hash(1)",
 "controller&.known_hash", "controller.known_hash; controller.known_hash",
 "controller.send(:known_hash)", "forward(controller,enabled)"].each do |replacement|
  begin
    Flow::Tail.new(Router::SOURCE.sub("controller.known_hash") { replacement }, :known_hash).analyze
  rescue Flow::Unknown
    next
  end
  raise replacement
end
puts "96 path comparisons, 6 refusals"
