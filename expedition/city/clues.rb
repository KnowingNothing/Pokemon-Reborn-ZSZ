module Azure
  class Canvas
    # Subtitles for the two taps and the returning signal, on the same
    # timeline as tools/knocks.py. Muting the sound keeps this clue visible.
    def clue(cue)
      return unless cue
      if [:ask,:answer].include?(cue)
        x=1078
        panel(x,127,286,66,NIGHT,GOLD,MENU+2,230)
        label(x+19,159,'敲击',18,WHITE,:left,MENU+3)
        taps=cue==:answer ? [0,0.23,1.05,1.38,1.82] : [0,0.23]
        taps.each_with_index do |t,i|
          age=@clock-@scene.changed_at-t
          u=x+90+i*31+(i>=2 ? 30 : 0)
          tint=i<2 ? GOLD : AQUA
          if age>=0
            mark(:disc,u,160,16,16,tint,MENU+5)
            r=20+age*81
            mark(:ring,u,160,r,r,tint,MENU+4,240-age*482) if age<0.49
          else
            mark(:ring,u,160,16,16,EDGE,MENU+4)
          end
        end
      else
        family_ticket(cue)
      end
    end

    # Both ticket halves were punched together. The print is the same on
    # each visit, but the owner field and the child's drawing change.
    def family_ticket(cue)
      x=915;y=133;w=444;h=234
      ink=0x3c5665; rim=0xbc9666; paper=0xffebbb
      z=MENU+3
      panel(x+6,y+9,w,h,NIGHT,NIGHT,z,132,8)
      panel(x,y,w,h,paper,rim,z+1,255,8)
      box(x+13,y+13,w-26,37,ink,z+2)
      label(x+31,y+32,'重 生 铁 路',19,paper,:left,z+3,true)
      label(x+w-28,y+32,'家 属 票    /    夜 班',17,paper,:right,z+3)
      label(x+29,y+88,'景 观 车 站',32,ink,:left,z+3,true)
      label(x+29,y+130,'持票人',16,ink,:left,z+3)
      label(x+107,y+128,{stub:'…', name:'沈  禾', signed:'沈 禾     阿 满'}[cue],21,ink,:left,z+3,true)
      17.times { |i| box(x+305,y+57+i*10,2,4,rim,z+2) }
      mark(:disc,x+306,y+178,23,23,ink,z+3)
      if cue==:signed
        icon(@g.pet.id,x+368,y+122,122,z+3)
      else
        mark(:compass,x+369,y+119,85,85,ink,z+3,153)
      end
      # A pencil river along the crease, with a moon reflected in it.
      48.times do |i|
        v=(5*Math.sin(i*0.21)+3*Math.sin(i*0.68)).round
        box(x+25+i*8,y+174+v,9,4,ink,z+2,120)
      end
      if cue==:signed || @scene.script_id==:last
        mark(:disc,x+257,y+196,23,23,ink,z+3)
        mark(:disc,x+250,y+190,19,19,paper,z+4)
      end
      label(x+26,y+205,'仅 限 当 日 使 用',15,ink,:left,z+3)
      label(x+362,y+206,'0712',18,ink,:center,z+3,true)
    end
  end
end
