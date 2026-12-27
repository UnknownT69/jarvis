/* Stands in for Claude Code: writes each line it's given to $HOME/heard,
   and how it was started to $HOME/args. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
int main(int argc, char **argv) {
  char line[8192], path[1024];
  snprintf(path, sizeof path, "%s/args", getenv("HOME"));
  FILE *a = fopen(path, "w");
  for (int i = 1; i < argc; i++) fprintf(a, "%s\n", argv[i]);
  fclose(a);
  snprintf(path, sizeof path, "%s/heard", getenv("HOME"));
  while (fgets(line, sizeof line, stdin)) {
    FILE *f = fopen(path, "a");
    fputs(line, f);
    fclose(f);
  }
  return 0;
}
