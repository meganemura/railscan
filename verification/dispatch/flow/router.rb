# Test input for the added shop service. Both positions are externally
# supplied and may alias. Class bindings belong to the synthetic harness.
module Router
  SOURCE = <<~SRC
    class PermitRouter
      def start(flag, first, second)
        if flag
          forward(first, flag)
        else
          forward(second, flag)
        end
      end
      private
      def forward(controller, enabled)
        controller.known_hash if enabled
      end
    end
  SRC
  PATH = "app/services/permit_router.rb"
end
