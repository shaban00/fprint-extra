/* pamtest SERVICE USER PASSWORD: run auth + account for USER and answer every
 * hidden prompt with PASSWORD. Prints "auth=<rc> account=<rc>" and exits 0
 * only if both succeed. */
#include <security/pam_appl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int
conv (int n, const struct pam_message **msg, struct pam_response **resp, void *data)
{
  struct pam_response *r = calloc (n, sizeof *r);

  if (!r)
    return PAM_BUF_ERR;
  for (int i = 0; i < n; i++)
    {
      switch (msg[i]->msg_style)
        {
        case PAM_PROMPT_ECHO_OFF:
          r[i].resp = strdup ((const char *) data);
          break;
        case PAM_PROMPT_ECHO_ON:
          r[i].resp = strdup ("");
          break;
        default:
          fprintf (stderr, "  pam: %s\n", msg[i]->msg);
        }
    }
  *resp = r;
  return PAM_SUCCESS;
}

int
main (int argc, char **argv)
{
  pam_handle_t *h;
  struct pam_conv c = { conv, NULL };
  int a, m = -1;

  if (argc != 4)
    {
      fprintf (stderr, "usage: pamtest SERVICE USER PASSWORD\n");
      return 2;
    }
  c.appdata_ptr = argv[3];
  if (pam_start (argv[1], argv[2], &c, &h) != PAM_SUCCESS)
    return 2;
  a = pam_authenticate (h, 0);
  if (a == PAM_SUCCESS)
    m = pam_acct_mgmt (h, 0);
  printf ("auth=%s account=%s\n", pam_strerror (h, a),
          m == -1 ? "-" : pam_strerror (h, m));
  pam_end (h, a);
  return (a == PAM_SUCCESS && m == PAM_SUCCESS) ? 0 : 1;
}
