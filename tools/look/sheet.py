import sys,glob,os
from PIL import Image,ImageDraw
out,cols,w=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]); fs=sys.argv[4:]
ims=[]
for f in fs:
    im=Image.open(f).convert('RGB'); g=im.convert('L'); h=g.histogram(); n=sum(h)
    def pc(p):
        s=0
        for i,v in enumerate(h):
            s+=v
            if s>=p*n: return i
    st="p5=%d p50=%d p95=%d"%(pc(.05),pc(.5),pc(.95)); name=os.path.basename(f)
    print(name,st)
    im=im.resize((w,int(im.height*w/im.width))); ImageDraw.Draw(im).text((6,4),name+" "+st,fill=(255,255,0)); ims.append(im)
H=max(i.height for i in ims); rows=-(-len(ims)//cols)
s=Image.new('RGB',(cols*w,rows*H))
for k,i in enumerate(ims): s.paste(i,((k%cols)*w,(k//cols)*H))
s.save(out,quality=88)
