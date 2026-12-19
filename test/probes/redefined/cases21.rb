# [name, source, run-time expression, target]: the type written for the target must hold the value.
# An interpolated class_eval is read only with SIGFACTORY_INTERPOLATED_EVAL=1;
# with the switch off the target stays untyped, which is sound.
CASES = [
  ["IE1 interpolated class_eval defines the target", <<~RUBY, "Box.new.title", "Box#title"],
    class Box
      def self.has_markup(name)
        class_eval <<-CODE
          def \#{name}
            "s"
          end
        CODE
      end
      def title = 1
    end
    Box.has_markup :title
  RUBY
  ["IE2 interpolated class_eval of another name", <<~RUBY, "Box.new.title", "Box#title"],
    class Box
      def self.has_markup(name)
        class_eval <<-CODE
          def \#{name}
            "s"
          end
        CODE
      end
      def title = 1
    end
    Box.has_markup :text
  RUBY
  ["IE3 computed call of the macro", <<~RUBY, "Box.new.title", "Box#title"],
    class Box
      def self.has_markup(name)
        class_eval <<-CODE
          def \#{name}
            "s"
          end
        CODE
      end
      def title = 1
    end
    key = :title
    Box.has_markup key
  RUBY
  ["IE4 body interpolation of a call", <<~RUBY, "Box.new.title", "Box#title"],
    class Box
      def self.has_markup(name)
        class_eval <<-CODE
          def \#{name}
            1
          end
          \#{payload}
        CODE
      end
      def self.payload = "def title; 's'; end"
      def title = 1
    end
    Box.has_markup :text
  RUBY
  ["IE5 computed send with an argument", <<~RUBY, "Box.new.title", "Box#title"]
    class Box
      def self.has_markup(name)
        class_eval <<-CODE
          def \#{name}
            "s"
          end
        CODE
      end
      def title = 1
    end
    Box.public_send(:has_markup, :title)
  RUBY
].freeze
