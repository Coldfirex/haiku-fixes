FRAG=4096*96; MBP=512
def frag_len(v): return min(sum(l for b,l in v), FRAG)
def advance(v):
    n=FRAG; out=[]
    for b,l in v:
        if l<=n: n-=l; out.append((b+l,0)); continue
        out.append((b+n,l-n)); n=0
    return out
def old_td(v):
    cnt=sum((l+MBP-1)//MBP for b,l in v); trbs=[]; i=0; off=0
    for _ in range(cnt):
        b,l=v[i]; t=min(l-off,MBP); trbs.append(t); off+=t
        if off==l: i+=1; off=0
    return trbs
def new_td(v):
    left=frag_len(v); trbs=[]
    for b,l in v:
        off=0
        while off<l and left>0:
            t=min(l-off,left,MBP,0x10000-((b+off)&0xffff)); trbs.append(t); off+=t; left-=t
    return trbs
# 409600-byte read in 16 physically scattered 25600-byte vectors
v=[(0x100000*k, 25600) for k in range(16)]
for name,f in (("old",old_td),("new",new_td)):
    td1=f(v); v2=advance(v); td2=f(v2)
    print(f"{name}: TD1 {sum(td1)} bytes (stack counts {frag_len(v)}), "
          f"TD2 {sum(td2)} bytes in {len(td2)} TRBs, {td2.count(0)} zero-length; fragment 2 should be {frag_len(v2)}")
