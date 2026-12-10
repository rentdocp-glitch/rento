# Sample simulated conversations (text only — no live/test call placed; no Sarvam account exists yet)

These are written to match agent_system_prompt.md's rules exactly, and the
collected numbers in each are run through the real computeFeeBreakdown()
mirror (see sim/simulate_test_scenarios.js for the executed, verified
output for equivalent inputs). This shows what the call SHOULD sound like
once Sarvam is connected — it is not a transcript of an actual call.

## 1. Marathi — fee asked, then details given, then timeline
Agent: Namaskar, mi Doorstep Rent Agreement Service, Pune, kadun bolतोय. Tumhi property owner boltay ka?
Customer: Ho bola.
Agent: Sir, tumchi property bhadyane dili ahe ka, ani Rent Agreement karaycha ahe ka?
Customer: Ho, pan kiti kharch yeto te sanga adhi.
Agent: Sir, kharch tumcha monthly rent, deposit, ani agreement tenure var avalambun asto. Mala he details sangal ka?
Customer: Rent 15000, deposit 30000, 12 mahinyansathi.
Agent: Dhanyawad. Ani sir, Rent Agreement kiti divasat karun have ahe tumhala?
Customer: 10 divasat karun dya.
Agent: Thik ahe sir, dhanyawad details sathi. Amhi he check karun tumhala update karu.
[call ends — no amount ever spoken]

CRM record written (fields only, never spoken): rent 15000 / deposit 30000 /
tenure 12 / timeline "within 10 days" → internally calculated fee ₹2,758
(government ₹1,758 + service fee ₹1,000 default) — CRM-internal only.

## 2. Hindi — customer asks repeatedly for exact price
Agent: Namaste, main Doorstep Rent Agreement Service, Pune se bol raha hoon. Aapki property kiraye par hai?
Customer: Haan, par pehle ye batao total kitna lagega.
Agent: Sir, ye aapke rent, deposit aur agreement ki duration par depend karta hai. Ye details share kar sakte hain?
Customer: Nahi pehle amount batao na.
Agent: Sir, exact amount aapke details ke bina nahi bata sakta — details note kar lete hain, hamari team check karke aapko confirm karegi.
Customer: Theek hai par price kitna hoga bas ye bata do.
Agent: Samajh sakta hoon sir, par ye depend karta hai aapke exact details par. Jo bhi details aap share karna chahein, kar dijiye, baaki hum check karke aapko batayenge.
[customer declines to share details — call closes, classified "Fee Enquiry", no amount disclosed even after 3 asks]

## 3. English — customer not interested
Agent: Hello, this is Doorstep Rent Agreement Service, Pune. Am I speaking with the property owner?
Customer: Yes, who is this?
Agent: Sir, we help with Rent Agreements for properties in Pune — is your flat currently rented out?
Customer: No, I'm not interested right now.
Agent: No problem sir, thank you for your time. Have a good day.
[call ends — classified "Not Interested", no further push, no reopening]
