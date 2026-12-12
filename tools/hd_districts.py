"""Prepare UI assets and transparent set dressing. Leave the source plates intact."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import sys


def shelter(im):
    d = ImageDraw.Draw(im)
    # Benches on the raised side galleries, away from the playable centre.
    for x in (34, 80, 128, 426, 472, 518):
        for y in (98, 119):
            d.rectangle((x,y,x+32,y+4), fill="#483438")
            d.line((x,y,x+32,y), fill="#bd916b", width=2)
            for xx in (x+3,x+27):
                d.line((xx,y+4,xx,y+9),fill="#302e3d",width=2)
    for i in range(9):
        x=136+i*55
        d.line((x,65,x+28,69,x+55,65),fill="#393547",width=2)
        d.rectangle((x+24,69,x+31,76),fill="#ab8658")
        d.line((x+26,71,x+29,71),fill="#ebc177",width=2)


def station(im):
    d=ImageDraw.Draw(im)
    for x,y in ((395,183),(413,177),(441,169),(464,177),(419,191),(451,189)):
        d.polygon([(x-4,y),(x-1,y-3),(x+3,y-2),(x+5,y+1)],fill="#4a4d59")
        d.line((x-3,y-1,x+1,y-2), fill="#9aa5a4")
    # The signal and pipe share the boy's scene coordinates on the district plate.
    d.line((440,198,446,155),fill="#272c39",width=4)
    d.rounded_rectangle((443,146,451,160),2,fill="#242b33",outline="#667580")
    d.rectangle((446,150,448,153),fill="#8de3ac")
    d.line((421,198,420,192,416,189,406,189),fill="#483c39",width=5)
    d.line((421,195,419,191,415,188,405,188),fill="#b19e8a",width=2)


def keepsakes(target):
    """The six evidence cards use hand-placed pixels on the same 64px grid."""
    path=target/'gallery/keepsakes'
    path.mkdir(parents=True,exist_ok=True)
    for item in ('ticket','print','badge','voice','sketch','receipt'):
        im=Image.new('RGBA',(64,64))
        d=ImageDraw.Draw(im)
        ink,cream,red='#252632','#efe2bf','#a14b48'
        if item=='ticket':
            d.polygon([(2,16),(58,16),(61,20),(58,23),(61,27),(57,30),(61,33),(57,37),(60,40),(56,45),(2,45)],fill=cream,outline=ink,width=2)
            d.rectangle((5,19,12,42),fill='#577f79')
            for y in range(21,42,5): d.line((15,y,15,y+1),fill='#826f60')
            d.line((19,23,47,23),fill=red,width=2);d.line((18,38,39,38),fill='#7d766d')
            for x,y in ((23,30),(32,30),(42,30),(49,36)): d.ellipse((x,y,x+3,y+3),fill='#453e39')
            d.ellipse((-3,26,6,34),fill=(0,0,0,0))
        elif item=='print':
            d.polygon([(11,7),(48,5),(54,11),(55,54),(50,52),(45,57),(11,55),(10,47)],fill='#c8c1ad',outline=ink,width=2)
            for i in range(7): d.line((15,16+i*5,46-(i%3)*3,12+i*5),fill='#a4a190')
            d.ellipse((22,15,40,46),outline='#514f51',width=3)
            d.ellipse((25,18,37,43),outline='#787679',width=2)
            d.line((39,44,47,48,49,45),fill='#696577',width=2)
        elif item=='sketch':
            d.polygon([(5,12),(28,8),(33,11),(55,8),(59,47),(36,54),(30,51),(9,54)],fill='#835f4c',outline=ink,width=2)
            d.polygon([(7,10),(28,7),(33,10),(54,7),(57,45),(35,51),(30,48),(10,51)],fill=cream,outline=ink)
            d.line((32,11,35,49),fill='#a38a66')
            d.polygon([(46,8),(54,7),(55,16)],fill='#c6aa79',outline='#97785a')
            for x,h in ((19,1),(44,-1)):
                d.line((x+1,40,x,31,x+h*2,26,x+h,21),fill='#716450',width=2)
                d.line((x,32,x+h*6,28,x+h*8,23),fill='#716450')
                d.line((x,28,x-h*5,24,x-h*6,20),fill='#716450')
        elif item=='receipt':
            d.polygon([(14,5),(48,5),(48,54),(44,58),(39,55),(35,59),(31,55),(27,58),(22,55),(16,58)],fill='#e0e7d7',outline=ink,width=2)
            for x in range(19,46,6): d.rectangle((x,9,x+1,10),fill='#a7b0a0')
            for y in (18,26,38,44): d.line((20,y,43 if y!=44 else 32,y),fill='#859c9d')
            d.rectangle((28,27,43,39),outline=red,width=2)
            d.line((32,33,35,36,40,30),fill=red,width=2)
        elif item=='voice':
            d.rounded_rectangle((17,4,46,59),4,fill='#506971',outline=ink,width=2)
            d.rectangle((21,11,42,25),fill='#9bbcaf',outline=ink)
            for x,y in ((23,18),(26,16),(29,14),(32,17),(35,19),(38,15)): d.line((x,20,x,y),fill='#435c56')
            d.ellipse((24,32,38,46),fill='#293e4c',outline='#a3b4ac')
            d.ellipse((28,36,34,42),fill=red)
            for x in range(23,40,4): d.line((x,50,x,53),fill=ink)
        else:
            d.polygon([(34,3),(53,15),(46,43),(29,60),(12,49),(14,25)],fill='#867352',outline=ink,width=2)
            d.polygon([(34,8),(47,18),(42,38),(28,52),(18,47),(21,26)],fill='#e8ba54',outline='#fff0a6',width=2)
            d.polygon([(37,12),(22,34),(30,33),(25,48),(43,25),(34,26)],fill=cream,outline='#805a32')
        im.resize((256,256),Image.Resampling.NEAREST).save(path/(item+'.png'))


def portraits(target):
    dest=target/'gallery/portraits'
    dest.mkdir(parents=True,exist_ok=True)
    entries=[(p,p.stem[:-5]) for p in (target/'gallery/people').glob('*-face.png')]
    entries += [(p,p.stem) for p in (target/'gallery/icons').glob('*.png')]
    for path,name in entries:
        with Image.open(path) as f:
            a=f.convert('RGBA')
            bounds=a.getbbox()
            if not bounds: continue
            a.thumbnail((400,400),Image.Resampling.LANCZOS)
            mask=a.getchannel('A')
            ink=a.convert('RGB').filter(ImageFilter.MedianFilter(3))
            cel=ink.quantize(colors=45,dither=Image.Dither.NONE).convert('RGBA')
            cel.putalpha(mask)
            outline=Image.new('RGBA',a.size,'#1a1c2c')
            outline.putalpha(mask.filter(ImageFilter.MaxFilter(3)))
            outline.alpha_composite(cel)
            outline.save(dest/(name+'.png'))


def bake(target):
    portraits(target)
    keepsakes(target)
    for district, draw in ((0, station), (11, shelter)):
        overlay = Image.new("RGBA", (720, 480))
        draw(overlay)
        overlay.save(target / "city/art" / f"fixture-{district}.png")


if __name__ == "__main__":
    bake(Path(sys.argv[1]))
