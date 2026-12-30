// Stands in for the call to the registrar, and always fails.
#include <stdio.h>
#include <user_group.h>
#include <util/KMessage.h>
namespace BPrivate {
status_t send_authentication_request_to_registrar(KMessage&, KMessage&) { puts("    (creating the user fails)"); fflush(stdout); return B_NOT_ALLOWED; }
}
