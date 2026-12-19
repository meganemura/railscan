require "steep"
require_relative "../../../tmp/effects2/nullable_frames"
require_relative "../../../tmp/effects2/source_snapshot"

openers = {
  private_send: "relay.__send__(:carry, outsider, false)",
  bound: "relay.method(:carry).call(outsider, false)",
  exposed: "Class.new(ParcelRelay) { alias_method :go, :carry; public :go }.new.go(outsider,false)",
  singleton: "relay.define_singleton_method(:carry) { |_,_| super(outsider,false) }; relay.start(false,nil)"
}

def execute(src, call, mark = false)
  scope = Module.new
  scope.module_eval("class ParcelTicket; def #{mark ? :mark : :stamp} = 1; end\n" + src)
  scope.module_eval(<<~SRC)
    outsider = Object.new
    def outsider.stamp = :outside
    def outsider.mark = :collision
    relay = ParcelRelay.new
    #{call}
  SRC
end

[true, false].each do |optional|
  src = <<~SRC
    class ParcelRelay
      def start(flag,other)
        if flag
          carry(nil, #{optional})
        else
          carry(ParcelTicket.new,true)
        end
      end
      private
      def visit(item) = carry(item,false)
      def carry(payload,again)
        visit(payload) if again
        payload&.stamp
      end
    end
  SRC
  claims = %w[visit carry].to_h { [_1, Set["nil","::ParcelTicket"]] }
  Dir.mktmpdir do |root|
    File.write("#{root}/relay.rb", src)
    snapshot = SourceSnapshot.new(root, [])
    check = lambda do
      tree = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("relay.rb", 1, source: File.read("#{root}/relay.rb")))
      NullableFrames.check(tree, claims, constructor: :ParcelTicket, observer: :stamp) &&
        snapshot.matches?(["relay.rb"])
    end
    raise unless check.call == optional
    amended = src.sub("stamp","mark")
    raise unless execute(src,"relay.start(false,nil)") == 1 && execute(amended,"relay.start(false,nil)",true) == 1
    openers.each do |name, code|
      # A file inside the inventory and a callback outside it are different threats.
      File.write("#{root}/extra.rb", code)
      raise if check.call
      File.unlink("#{root}/extra.rb")
      raise unless check.call == optional
      pair = [src,amended].map { execute(_1, code, _1 == amended) }
      raise unless pair == [:outside,:collision]
      puts [optional,name,check.call,pair].inspect
    end
  end
end
