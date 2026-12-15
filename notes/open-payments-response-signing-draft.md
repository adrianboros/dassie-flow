# Draft: signed answers for Open Payments

**Status: a draft for the owner to review. Not filed, not sent, not discussed with anyone.** It
exists so the idea is written down with what is known and what is not. Whether and when to put it to
the Open Payments maintainers is the owner's decision, and this project does not file anything
there.

Labels as elsewhere: *source* (a specification or Dassie's code at the pin `610efe75`),
*runtime observation* (a run, with its evidence file), *inference*. Open Payments pages were read
on 15 December 2026; only the two pages named below were read, not the full specification, the
OpenAPI files or the GNAP text. That has to be done before anything is filed.

## The problem

A front door sits between an ordinary Open Payments client and a node. It terminates TLS, so it
reads and can change every answer. A client that cannot tell who produced an answer must trust
whoever holds the domain and certificate.

*Runtime observation* ([`../evidence/s5-3-d7.md`](../evidence/s5-3-d7.md)): a stand-in at the front
door's position changed an answer to name `https://attacker.example/gnap` as the authorisation
server, three ways (changed body, signature stripped, re-signed with the door's own key). The Open
Payments Elixir SDK took all three. Only this SDK was run. Dassie's own verifier refused all of
them.

## What Open Payments specifies today

*Source*, [HTTP message signatures](https://openpayments.dev/identity/http-signatures/) (last
reviewed 29 Sep 2026) and [Client keys](https://openpayments.dev/identity/client-keys/) (last
reviewed 2 Nov 2026):

- Messages sent by clients are signed with HTTP message signatures, Ed25519, following the GNAP
  specification's section on HTTP signatures. The page names two aims: authenticity of the
  requester and integrity of message fields.
- A client's keys are a registry, published for a client with a wallet address at
  `<wallet address>/jwks.json`; a request names its key with `keyId`.
- Neither page mentions signing the **answers** a server gives.

*Inference:* a client built to the standard has nothing to check an answer against except the HTTPS
certificate of the host it called.

## What Dassie does

*Source*, `spec/areas/payments.md#signed-responses` and `#the-dassie-field`, `httpsig.rs`:

- The node signs every Open Payments answer under a name, errors included, in the same
  RFC 9421 format, tagged `dassie`, Ed25519.
- The signature covers `@status`, the body's `content-digest`, and the request's `@method`,
  `@target-uri` and a `dassie-nonce` the client chose, so an old answer cannot be replayed.
- The key ID carries the node's public keys. A client checks that they hash to the node ID in the
  first label of the host it fetched, and that the signature verifies. The key is therefore bound to
  the **name**, not to what the host serves, so the party that answers for the host cannot
  substitute its own.
- A wallet address document may carry an optional `dassie` object, which the Open Payments schema
  already lets other clients ignore.
- Dassie's own text says that additions to Open Payments that let every client check are to be
  proposed to the Interledger Foundation (`spec/areas/payments.md`, HTTP routes).

## A sketch of a general version

*Inference throughout: nothing here was built or tested.*

1. **Optional response signing.** A server may sign its answers with an HTTP message signature that
   covers the status, the body digest, and the request's method, target URI and a client-supplied
   nonce. Existing servers and clients keep working. A client chooses whether to require it.
2. **Say that it is supported.** The wallet address document would carry a property naming the key
   (or key set) that signs answers, and whether signing is on. A client that finds it can require
   the signature; one that does not know it ignores it.
3. **Errors are signed too.** A refusal is as open to change as an answer.
4. **Reuse what exists:** the signature format, the Ed25519 algorithm, `keyId`, and the `jwks.json`
   registry layout the specification already has for clients.

## The part that does not generalise easily

If the signing key is published in a document served **by the same host** the client called, then
whoever controls that host controls the document, and can publish a key of their own. That is
exactly the front door's position, so a key in the wallet address document would not stop the
attack described above. It would only help against something that can change answers in transit but
cannot change the document, which is a smaller class.

Dassie's answer is to put the key's hash in the name (the node ID in the host's first label), so the
name itself commits to the key. A general proposal needs some binding of that kind: a name or
address that commits to a key, a key the client already holds or pins, or a key found through a
channel the host does not control. *Inference.* Which of these fits Open Payments is the first
question for its maintainers, and it may not have a good answer for wallets that live under a
provider's own domain.

## What stays Dassie's

The node ID, the two-key scheme (Ed25519 plus the post-quantum key the node ID commits to), the
`dassiepay.net` default domain and the rule that a node checks answers only under it, and the name
holders read from the registrars' lists. These explain how Dassie binds a key to a name; they are
not part of a general proposal.

## Open questions

- Where the response key is published, and who may sign when the wallet, the authorisation server
  and the resource server are different parties.
- Rotation and revocation of a response key.
- Whether the nonce can be a header every server is expected to echo, and how an answer without a
  nonce is treated.
- Cost and compatibility: caches and proxies that rewrite headers, and bodies of other types.
- Whether the maintainers see this as part of the specification, a profile, or an extension that
  servers such as Dassie keep to themselves.

## Before anything is filed

- Read the Open Payments specification, the OpenAPI files and the GNAP section it follows, and
  correct this draft where they say something different.
- Run at least one more client (for example the TypeScript SDK) through the forged answers, so the
  statement "plain clients accept them" rests on more than one.
- Check the Open Payments repository for an existing issue or discussion on signed responses.
- Decide with the owner where it goes (an issue, a discussion, or a conversation first) and in whose
  name.
