/* Stand-in for pam_fprintd.so in PAM tests.
 * Appends "<service> <user>" to /run/fake-fprintd.log on every call, then
 * returns what pam_fprintd 1.94 returns for the case named in
 * /run/fake-fprintd.result:
 *   match    PAM_SUCCESS
 *   nomatch  PAM_MAXTRIES          (every try was a non-matching finger)
 *   unavail  PAM_AUTHINFO_UNAVAIL  (timeout, Ctrl+C, no prints, no device)
 *   error    PAM_AUTH_ERR          (other errors) */
#define PAM_SM_AUTH
#include <security/pam_modules.h>
#include <stdio.h>
#include <string.h>

PAM_EXTERN int
pam_sm_authenticate (pam_handle_t *pamh, int flags, int argc, const char **argv)
{
  const char *user = NULL, *service = NULL;
  char buf[16] = "";
  FILE *f;

  (void) flags; (void) argc; (void) argv;
  pam_get_item (pamh, PAM_USER, (const void **) &user);
  pam_get_item (pamh, PAM_SERVICE, (const void **) &service);
  if ((f = fopen ("/run/fake-fprintd.log", "a")))
    {
      fprintf (f, "%s %s\n", service ? service : "?", user ? user : "?");
      fclose (f);
    }
  if ((f = fopen ("/run/fake-fprintd.result", "r")))
    {
      if (!fgets (buf, sizeof buf, f))
        buf[0] = '\0';
      fclose (f);
    }
  if (strncmp (buf, "match", 5) == 0)
    return PAM_SUCCESS;
  if (strncmp (buf, "nomatch", 7) == 0)
    return PAM_MAXTRIES;
  if (strncmp (buf, "unavail", 7) == 0)
    return PAM_AUTHINFO_UNAVAIL;
  return PAM_AUTH_ERR;
}

PAM_EXTERN int
pam_sm_setcred (pam_handle_t *pamh, int flags, int argc, const char **argv)
{
  (void) pamh; (void) flags; (void) argc; (void) argv;
  return PAM_SUCCESS;
}
