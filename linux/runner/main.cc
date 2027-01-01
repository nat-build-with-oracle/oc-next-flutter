#include "my_application.h"

#include <sys/stat.h>

int main(int argc, char** argv) {
  // What is kept of the chats is for this account alone: every file and folder of the app, from the start.
  umask(077);
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
