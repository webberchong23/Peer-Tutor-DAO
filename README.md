# 🎓 Peer Tutor DAO

A decentralized autonomous organization for peer-to-peer tutoring with automated time tracking and payments on the Stacks blockchain.

## 🌟 Features

- **👩‍🏫 Tutor Registration**: Tutors can register with their hourly rates and build reputation
- **📅 Session Management**: Start and end tutoring sessions with automatic time tracking
- **💰 Auto-Payments**: Smart contract handles payments based on session duration
- **⭐ Rating System**: Students can rate tutors to build trust and reputation
- **🏦 Escrow System**: Secure fund management with deposit and withdrawal features
- **📊 Platform Fees**: Configurable fee structure for platform sustainability

## 🚀 Quick Start

### For Tutors

1. **Register as a tutor:**
```clarity
(contract-call? .peer-tutor-dao register-tutor "Math Expert" u50)
```

2. **Update your hourly rate:**
```clarity
(contract-call? .peer-tutor-dao update-tutor-rate u75)
```

3. **Toggle availability:**
```clarity
(contract-call? .peer-tutor-dao toggle-tutor-status)
```

### For Students

1. **Deposit funds:**
```clarity
(contract-call? .peer-tutor-dao deposit-funds)
```

2. **Start a tutoring session:**
```clarity
(contract-call? .peer-tutor-dao start-session 'ST1TUTOR... "Calculus Help")
```

3. **End the session:**
```clarity
(contract-call? .peer-tutor-dao end-session u1)
```

4. **Rate your tutor:**
```clarity
(contract-call? .peer-tutor-dao rate-tutor 'ST1TUTOR... u8500)
```

## 📖 Contract Functions

### Read-Only Functions

- `get-tutor(tutor)` - Get tutor information
- `get-session(session-id)` - Get session details
- `get-student-balance(student)` - Check student balance
- `get-platform-fee()` - Current platform fee
- `calculate-session-cost(session-id)` - Calculate session cost

### Public Functions

- `register-tutor(name, hourly-rate)` - Register as a tutor
- `update-tutor-rate(new-rate)` - Update hourly rate
- `deposit-funds()` - Deposit STX for sessions
- `start-session(tutor, subject)` - Begin tutoring session
- `end-session(session-id)` - End session and process payment
- `rate-tutor(tutor, rating)` - Rate tutor (1-10000 scale)
- `withdraw-student-funds(amount)` - Withdraw unused funds
- `toggle-tutor-status()` - Toggle tutor availability

## 💡 How It Works

1. **🔐 Registration**: Tutors register with their expertise and hourly rates
2. **💳 Funding**: Students deposit STX tokens to their account balance
3. **📚 Session Start**: Students book sessions with available tutors
4. **⏱️ Time Tracking**: Smart contract tracks session duration in blocks
5. **💸 Auto-Payment**: When sessions end, payments are automatically processed
6. **📈 Reputation**: Rating system helps build tutor credibility

## 🔧 Technical Details

- **Blockchain**: Stacks (Clarity v3)
- **Time Tracking**: Based on Stacks block height (1 block ≈ 10 minutes)
- **Payment**: Automatic STX transfer upon session completion
- **Fee Structure**: Configurable platform fee (default 5%)
- **Rating Scale**: 1-10000 (allows for decimal precision)

## 🛡️ Security Features

- **Fund Escrow**: Student funds are held securely until session completion
- **Access Control**: Only session participants can end sessions
- **Balance Checks**: Ensures sufficient funds before session start
- **Owner Controls**: Platform fee management restricted to contract owner

## 📊 Economics

- **Hourly Rates**: Set by individual tutors in STX
- **Platform Fee**: Small percentage added to session cost
- **Duration**: Minimum 1 hour billing, calculated in Stacks blocks
- **Reputation**: Higher ratings can command premium rates

## 🎯 Use Cases

- **📚 Academic Tutoring**: Math, Science, Languages
- **💼 Professional Skills**: Coding, Design, Business
- **🎨 Creative Arts**: Music, Art, Writing
- **🏃 Fitness Coaching**: Personal training, Nutrition
- **🎪 Hobby Teaching**: Cooking, Gaming, Crafts

## 🔮 Future Enhancements

- Multi-token support (SIP-010 tokens)
- Group tutoring sessions
- Subscription-based learning
- NFT certificates for completed courses
- Integration with external calendar systems

---

*Built with ❤️ on Stacks blockchain*
