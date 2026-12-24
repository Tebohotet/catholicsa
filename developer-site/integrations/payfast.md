# PayFast (payments)

[PayFast](https://www.payfast.co.za) handles payment processing (donations and similar).

## Cloud Functions involved

- `createPayfastPayment` - starts a payment.
- `payfastNotify` - the public HTTPS webhook PayFast calls back to confirm a payment. Being a *public* HTTPS function is why it needs its own IAM permission (`cloudfunctions.functions.setIamPolicy`, via the Cloud Functions Admin role) on a brand-new Firebase project - see [New Firebase project checklist](/setup/firebase-project-setup).

## Environment separation

Production and staging are separate Firebase projects with separate credentials (see [Environments](/overview/environments)), so test payments against staging can never touch real PayFast transactions tied to production.
