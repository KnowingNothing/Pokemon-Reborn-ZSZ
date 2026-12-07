module Azure
  module City
    module Stories
      # On-stage blocking, independent of the cast in the voiceover. No
      # inference of recognition from appearing on the same set.
      EXTRA={
        'ash'=>{2=>%i[spearow spearow]},'red'=>{2=>[:blue]},
        'brock'=>{1=>%i[misty],4=>[:molly]},
        'call'=>{3=>[:boss]}, 'twin'=>{1=>%i[ash dawn brock red pikachu piplup],
          5=>[:brock],8=>[:boss,:lance],9=>%i[ash red zhou delia]},
        'umbrella'=>{0=>%i[ash dawn brock],2=>[:lin]},'fold'=>{0=>[:celebi],2=>%i[ash pikachu celebi]},
        'dish'=>{0=>%i[jessie james meowth],2=>%i[jessie delia meowth]},
        'knot'=>{0=>%i[serena braixen],2=>%i[diancie lin]},
        'rest'=>{2=>[:zhou]},'cage'=>{2=>%i[lance boss ash]},
        'postmarks'=>{1=>%i[ash pikachu],2=>[:corsola],3=>[:misty],4=>%i[lin piplup],5=>[:mum]},
        'hearing'=>{3=>%i[game_boss boss red lance]},'shoulder'=>{2=>[:pikachu,:lin]},
        '1998'=>{2=>[:mewtwo]},'1999'=>{2=>%i[moltres articuno zapdos]},
        '2000'=>{2=>%i[molly delia]}, '2001'=>{2=>%i[sam misty brock]},
        '2002'=>{1=>[:latias]},'2003'=>{2=>[:max]},
        '2004'=>{2=>%i[deoxys rayquaza]},'2005'=>{2=>[:lucario]},
        '2007'=>{1=>[:palkia],2=>[:ash,:pikachu]},
        '2008'=>{2=>[:giratina]},'2009'=>{2=>%i[ash brock pikachu]},
        '2010'=>{2=>%i[zorua zoroark]},'2011b'=>{2=>[:zekrom]},'2011w'=>{2=>[:reshiram]},
        '2013'=>{2=>[:genesect]},'2014'=>{1=>[:xerneas]},'2016'=>{2=>[:volcanion]},
        '2019'=>{1=>[:james]},'2020'=>{0=>[:koko],2=>[:koko]}
      }
      # Only display excerpts that survive in the player's FIRST transcript.
      # The last quotation is absent until the player has answered the question.
      THREADS={
        'twin'=>[['call','两班要回'],['red','椅背'],['twin','不计入损失']],
        'fold'=>[['call','手指挪开'],['2001','这角折过去'],['fold','我怕你觉得']],
        'umbrella'=>[['twin','汝三人'],['2009','重新看见了少年'],['umbrella','恶念']],
        'dish'=>[['2000','多做一点饭'],['2019','其中一个爪印'],['twin','餐车门口'],['dish','借饭人']],
        'cage'=>[['call','领子里'],['1998','等着我出生'],['cage','明明知道疼']],
        'water'=>[['misty','原本有两道'],['2002','预留返航'],['water','一遍遍递交']],
        'knot'=>[['twin','我练了很久'],['serena','打在反面'],['2014','小口袋'],['knot','我这次会系了']],
        'rest'=>[['call','板凳抬起来'],['2007','空的半拍'],['rest','空白都得填']],
        'hearing'=>[['cage','每一个笔画'],['2011b','一路向左'],['2011w','一路向右'],['hearing','受害者拿自己']],
        'shoulder'=>[['ash','另一顶帽子'],['2017','肩膀疼不疼'],['shoulder','不疼了反而']],
        'postmarks'=>[['postmarks','姨表亲'],['postmarks','爷爷是亲兄弟'],['postmarks','奶奶和你外婆是亲姐妹']],
        'all'=>[['2006','另一头关掉'],['2016','问它自己'],['2020','亲属一栏'],['all','想在这两列车']]
      }
      def self.thread(book)
        return book.key if THREADS.key?(book.key)
        pair=THREADS.find { |_,links| links.any? { |id,_| id==book.key } }
        pair && pair.first
      end
      def self.quote(g,key,part)
        note=g.endings[key]
        return unless note
        note['words'].each do |place,lines|
          lines.each { |who,t| return [who.to_sym,t,place] if t.include?(part) }
        end
        nil
      end
    end
  end
end
