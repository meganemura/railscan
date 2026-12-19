# frozen_string_literal: true
# Run from the W2+C12 worktree with bundle exec ruby -Itest.
file = File.expand_path("test/literal_exit_shop_test.rb")
src = File.read(file)
src.sub!("          def label\n",<<'CODE') or raise
          def captured
            count = Integer("1", exception: params[:strict])
            @capture = count
            take(count)
            "count=#{count}"
          end

          def label
CODE
src.sub!("          private\n",<<'CODE') or raise
          private

          def take(value)
            value
          end
CODE
src.sub!("        text\n",<<'CODE') or raise
        assert_match(/private def take: \(untyped value\)/, text)
        refute_match(/@capture: .*Integer/, text)
        text
CODE
src.sub!("%w[label fixed]","%w[label fixed captured]") or raise
eval(src,TOPLEVEL_BINDING,file)
