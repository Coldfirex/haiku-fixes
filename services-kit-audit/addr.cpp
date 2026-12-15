#include <NetworkAddress.h>
#include <NetworkAddressResolver.h>
#include <netdb.h>
#include <stdio.h>
#include <string.h>
int main(){
 BNetworkAddress a("localhost",(uint16)4000); printf("BNetworkAddress(host,port): %s status %s\n",a.ToString().String(),strerror(a.InitCheck()));
 BNetworkAddressResolver r("localhost",(uint16)4000); uint32 c=0; BNetworkAddress b; while(r.GetNextAddress(&c,b)==B_OK) printf(" resolver: %s\n",b.ToString().String());
 int fl[]={0,AI_ADDRCONFIG,AI_NUMERICSERV}; for(int f:fl){addrinfo h={},*res; h.ai_flags=f;h.ai_family=AF_UNSPEC; int e=getaddrinfo("localhost","4000",&h,&res); printf("gai flags %x: %d:",f,e); if(!e) for(;res;res=res->ai_next) printf(" fam%d/st%d",res->ai_family,res->ai_socktype); puts("");}
}
