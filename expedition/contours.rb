module Azure
  # Optional, runtime-only diagonal reconstruction. Most Reborn walk frames
  # use 2x2 blocks per logical pixel. Render each as a 4x4 block, borrowing
  # up to three pixels from matching orthogonal neighbours at each corner.
  # Leave flat contours, isolated eyes and non-doubled sheets alone.
  module Contours
    def self.walk_sheet(src)
      w,h=src.width,src.height
      return src unless w%8==0 && h%8==0
      data=src.raw_data.unpack('V*')
      px=[]
      (h/2).times do |y|
        (w/2).times do |x|
          k=2*x+2*y*w
          v=data[k]
          return src unless data[k+1]==v && data[k+w]==v && data[k+w+1]==v
          px << (v<0x1000000 ? 0 : v)
        end
      end
      stride=2*w
      out=Array.new(stride*2*h,0)
      px.each_with_index do |c,i|
        x,y=i%(w/2),i/(w/2)
        # Do not sample across adjacent animation frames.
        n=(y%(h/8)==0) ? c : px[i-w/2]
        s=((y+1)%(h/8)==0) ? c : px[i+w/2]
        l=(x%(w/8)==0) ? c : px[i-1]
        r=((x+1)%(w/8)==0) ? c : px[i+1]
        p=4*(x+y*stride)
        4.times { |j| out.fill(c,p+j*stride,4) } unless c==0
        next if n==s || l==r
        out[p]=out[p+1]=out[p+stride]=n if l==n
        out[p+3]=out[p+2]=out[p+3+stride]=n if r==n
        p+=3*stride
        out[p]=out[p+1]=out[p-stride]=s if l==s
        out[p+3]=out[p+2]=out[p+3-stride]=s if r==s
      end
      sheet=Bitmap.new(stride,2*h)
      sheet.raw_data=out.pack('V*')
      sheet
    end
  end
end
