int data[4]={1,2,3,4}; int zero[100]; static int hidden=7; const char msg[]="hello";
__attribute__((weak)) int weakf(void){return 3;}
int add(int a,int b){return a+b+hidden++;}
int _start(void){ zero[1]=add(data[1],2); return zero[1]+msg[0]+weakf(); }
