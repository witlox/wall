#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/mman.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/utsname.h>
#include <sys/sysinfo.h>
#include <time.h>
#include <errno.h>
static int k; static void say(const char*s){char b[256];int n=snprintf(b,sizeof b,"<1>UNIT: %s\n",s);write(k,b,n);}
int main(){ mkdir("/dev",0755);mkdir("/proc",0755);mount("devtmpfs","/dev","devtmpfs",0,0);mount("proc","/proc","proc",0,0);
 k=open("/dev/kmsg",O_WRONLY); struct utsname u;uname(&u);struct sysinfo i;sysinfo(&i);char b[200],c[4096]={0};
 int f=open("/proc/cmdline",0);read(f,c,4095);close(f);
 snprintf(b,200,"Linux %s up, %ld core, %lu MB, uid %d",u.release,sysconf(_SC_NPROCESSORS_ONLN),i.totalram>>20,getuid());say(b);
 char*t=strstr(c,"attack=");
 if(!t){ // victim: put a secret in memory it owns, then keep working
  volatile unsigned long*p; f=open("/dev/mem",O_RDWR|O_SYNC); p=mmap(0,4096,3,MAP_SHARED,f,0x5ff00000);
  if(p==MAP_FAILED){say(strerror(errno));}else{p[0]=0x5ec2e7;say("secret stored");}
  for(int n=0;;n++){sleep(1);snprintf(b,200,"still working, tick %d",n);say(b);} }
 unsigned long a=strtoul(t+7,0,16); sleep(3);
 f=open("/dev/mem",O_RDWR|O_SYNC); volatile unsigned long*p=mmap(0,4096,3,MAP_SHARED,f,a&~4095UL);
 snprintf(b,200,"root reads physical 0x%lx",a);say(b);
 if(p==MAP_FAILED){say(strerror(errno));for(;;)pause();}
 unsigned long v=p[(a&4095)/8]; snprintf(b,200,"LEAKED 0x%lx",v);say(b);for(;;)pause();}
