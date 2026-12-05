# Simulates the count and build loops of XHCI::SubmitNormalRequest() for
# physical transfers with xhci-physical-fragment applied, over random
# vector layouts and max_burst_payload sizes, with AdvanceByFragment()
# between fragments. Checks that both loops agree, that every fragment is
# covered, and that no TRB crosses a 64 KiB or max_burst_payload boundary.
#   python3 trb_split_check.py
import random
def L(addr,tdoff,vecleft,fragleft,mbp):
    l=min(vecleft,fragleft); l=min(l, mbp - tdoff%mbp); return min(l, 0x10000-(addr&0xffff))
FRAG=384*1024
def run(vecs,mbp):
    # advance by fragments like AdvanceByFragment
    vecs=[list(v) for v in vecs]; total=sum(v[1] for v in vecs); done=0
    while done<total:
        fl=min(FRAG,sum(v[1] for v in vecs))
        # count
        left=fl; cnt=0
        for b,ln in vecs:
            off=0
            while off<ln and left>0:
                x=L(b+off,fl-left,ln-off,left,mbp); assert x>0; off+=x; left-=x; cnt+=1
            if left==0: break
        # build
        rem=fl; i=0; voff=0; trbs=[]
        for _ in range(cnt):
            while vecs[i][1]==0: i+=1
            a=vecs[i][0]+voff
            x=L(a,fl-rem,vecs[i][1]-voff,rem,mbp)
            trbs.append((a,x,fl-rem)); voff+=x
            if voff==vecs[i][1]: i+=1; voff=0
            rem-=x
        assert rem==0, rem
        for a,x,t in trbs:
            assert (a//0x10000)==((a+x-1)//0x10000), "64k"
            assert (t//mbp)==((t+x-1)//mbp), "mbp"
        # AdvanceByFragment
        length=FRAG
        for v in vecs:
            if v[1]<=length: length-=v[1]; v[1]=0; continue
            v[0]+=length; v[1]-=length; break
        done+=fl
    return True
random.seed(1); n=0
for _ in range(3000):
    mbp=random.choice([512,1024,1024*4,1024*16,1024*48])
    vecs=[]; 
    for _ in range(random.randint(1,40)):
        base=random.randrange(0,1<<31,4096)+random.choice([0,0,512,2048,100]); ln=random.choice([4096,8192,2048,65536,100000,512*1024])
        vecs.append((base,ln))
    run(vecs,mbp); n+=1
print("ok",n)
