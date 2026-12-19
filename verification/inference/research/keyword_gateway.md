## A keyword splat at a constructor edge

Research input Pc2f77cb93f217209 has four constructor inputs. The real
path needs a record surviving filter_map. Start with fresh records to
separate the binding problem from ownership and mutation. D4 instead
packs ordinary labels into a single positional parameter.

Use Ruby 4.0.9 and main a91293ad. From the product root run
bundle exec ruby -Itest PATH/keyword_gateway.rb scarp and then steep.
Save stdout separately. Compare with ruby PATH/keyword_compare.rb
MODE SCARP_LOG STEEP_LOG. Run ruby PATH/keyword_inline_test.rb too.

| Environment | MODE | Value positions |
| --- | --- | --- |
| none | direct | 1 to 10 of 11 |
| FIELD=1 | field | 1 to 10 of 11 |
| LOCAL=1 | held | 1 to 1 of 11 |
| LOCAL=1 WRITE=1 | held | 1 to 1 of 11 |

Count five method results including the unchanged void constructor,
three inputs and three fields. Void is not counted as a value.
A literal or scalar conditional at each label can use the ordinary
checker-resolved new edge. A local joining two records instead gives
a checker error in this fixture. Keep that edge open even if the parser
can see its shape. Revoke on a changed source, target set, boot, writer
or caller set. Assume the ordinary constructor, stable lexical constants,
no binding mutation, no reflection and complete checked callers. The
hook only refines arguments. It cannot override a call refusal.
