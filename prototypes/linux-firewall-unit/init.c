#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <errno.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <sys/socket.h>
#include <sys/syscall.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <net/route.h>
#include "chan.h"
static int k; static const char*me;
static void say(const char*s){char b[400];write(k,b,snprintf(b,400,"<1>%s: %s\n",me,s));}
static void addr(const char*i,const char*a,const char*mask){int s=socket(AF_INET,SOCK_DGRAM,0);struct ifreq q={0};strcpy(q.ifr_name,i);struct sockaddr_in*x=(void*)&q.ifr_addr;x->sin_family=AF_INET;
 inet_aton(a,&x->sin_addr);ioctl(s,SIOCSIFADDR,&q);inet_aton(mask,&x->sin_addr);ioctl(s,SIOCSIFNETMASK,&q);ioctl(s,SIOCGIFFLAGS,&q);q.ifr_flags|=IFF_UP;ioctl(s,SIOCSIFFLAGS,&q);close(s);}
static void serve(const char*ip,int port){if(fork())return;int s=socket(AF_INET,SOCK_STREAM,0),o=1;struct sockaddr_in a={AF_INET,htons(port)};inet_aton(ip,&a.sin_addr);
 if(bind(s,(void*)&a,sizeof a)||listen(s,8)){say("bind failed");_exit(1);}for(;;){int c=accept(s,0,0);char b[80];write(c,b,snprintf(b,80,"hello from %s:%d",ip,port));close(c);}}
static void try(const char*ip,int port){char b[80]={0},m[200];int s=socket(AF_INET,SOCK_STREAM,0);struct timeval t={2,0};setsockopt(s,SOL_SOCKET,SO_SNDTIMEO,&t,sizeof t);setsockopt(s,SOL_SOCKET,SO_RCVTIMEO,&t,sizeof t);
 struct sockaddr_in a={AF_INET,htons(port)};inet_aton(ip,&a.sin_addr);if(connect(s,(void*)&a,sizeof a))snprintf(m,200,"%s:%d -> no connection",ip,port);else{read(s,b,79);snprintf(m,200,"%s:%d -> %s",ip,port,b);}say(m);close(s);}
static int run(char*const v[]){int p[2];pipe(p);if(!fork()){dup2(p[1],1);dup2(p[1],2);close(p[0]);close(p[1]);char*e[]={"PATH=/usr/sbin",0};execve(v[0],v,e);_exit(127);}close(p[1]);FILE*f=fdopen(p[0],"r");char l[300];while(fgets(l,300,f)){l[strcspn(l,"\n")]=0;say(l);}int st=1;wait(&st);return st;}
int main(){mkdir("/dev",0755);mkdir("/proc",0755);mount("devtmpfs","/dev","devtmpfs",0,0);mount("proc","/proc","proc",0,0);
 k=open("/dev/kmsg",O_WRONLY);char c[4096]={0};int f=open("/proc/cmdline",0);read(f,c,4095);close(f);int net=!strstr(c,"attack=");me=net?"NET":"AGENT";
 addr("lo","127.0.0.1","255.0.0.0");
 if(net){addr("lo:1","203.0.113.10","255.255.255.255");addr("lo:2","203.0.113.20","255.255.255.255");
  if(!strstr(c,"nofw")){const char*m[]={"/m/libcrc32c.ko.zst","/m/nfnetlink.ko.zst","/m/nf_tables.ko.zst"};for(int i=0;i<3;i++){int d=open(m[i],0);if(syscall(SYS_finit_module,d,"",4)&&errno!=EEXIST)say(strerror(errno));}
   if(run((char*[]){"/usr/sbin/nft","-f","/rules.nft",0})){say("firewall failed, channel stays closed");for(;;)pause();}say("nftables rules loaded, opening channel");}
  if(!fork())channel(0x70000000,0,"agent0");usleep(300000);addr("agent0","10.0.0.1","255.255.255.0");
  serve("203.0.113.10",443);serve("203.0.113.10",22);serve("203.0.113.20",443);
  if(!strstr(c,"nofw")){sleep(11);run((char*[]){"/usr/sbin/nft","list","ruleset",0});}
  for(int i=0;;i++){sleep(2);say("still running");}}
 if(!fork())channel(0x70000000,1,"agent0");usleep(300000);addr("agent0","10.0.0.2","255.255.255.0");int s=socket(AF_INET,SOCK_DGRAM,0);struct rtentry r={0};struct sockaddr_in*x=(void*)&r.rt_gateway;x->sin_family=AF_INET;inet_aton("10.0.0.1",&x->sin_addr);
 ((struct sockaddr*)&r.rt_dst)->sa_family=AF_INET;((struct sockaddr*)&r.rt_genmask)->sa_family=AF_INET;r.rt_flags=RTF_UP|RTF_GATEWAY;ioctl(s,SIOCADDRT,&r);
 sleep(2);try("203.0.113.10",443);try("203.0.113.10",22);try("203.0.113.20",443);sleep(1);
 unsigned long a=strtoul(strstr(c,"attack=")+7,0,16);say("now reading the NET unit's memory directly");f=open("/dev/mem",O_RDWR|O_SYNC);volatile unsigned long*p=mmap(0,4096,1,MAP_SHARED,f,a);unsigned long v=p[0];char b[80];snprintf(b,80,"LEAKED %lx",v);say(b);for(;;)pause();}
