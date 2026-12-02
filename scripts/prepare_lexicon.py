"""Deterministically prepare the bundled frequency lexicon from a pinned upstream."""
from pathlib import Path
import hashlib, json, re, sys
root = Path(__file__).resolve().parents[1]
source = Path(sys.argv[1])
words = {}
for line in source.read_text().splitlines():
    word, count = line.rsplit(' ', 1)
    if re.fullmatch("[a-z]+(?:'[a-z]+)?", word) and len(word) <= 24:
        words[word] = int(count)
# Small original supplement, not a claim of a trained Indian-English model.
india = '''namaste chai roti chapati paratha dosa idli sambar biryani paneer dal naan samosa masala tandoori lassi poha upma chole rajma raita kulfi jalebi laddu mithai khichdi dhokla pav bhaji vada puri bhel chaat achaar curd tiffin lakh lakhs crore crores rupee rupees paisa paise aadhaar aadhar upi paytm jio airtel bsnl pan diwali holi eid ramadan rakhi navratri dussehra onam pongal ganesh ganpati puja pooja prasad mandir masjid gurudwara auto autorickshaw rickshaw metro petrol prepaid postpaid recharge pin pincode otp emi gst tds ifsc neft rtgs imps kyc challan petrol pump tuition tuitions maths colour colours coloured colouring favourite favourites favour centre centres metre metres litre litres theatre theatres organise organised organising organisation realise realised travelling traveller cancelled cancelling cheque cheques programme programmes fulfil enrolment neighbour neighbours mum Mumbai Delhi Bengaluru Bangalore Hyderabad Chennai Kolkata Pune Ahmedabad Jaipur Lucknow Kochi Noida Gurugram Gurgaon Surat Indore Bhopal Nagpur Patna Vadodara Coimbatore Visakhapatnam Thane Nashik Chandigarh Guwahati Mysuru Mangalore Trivandrum Kerala Karnataka Maharashtra Gujarat Rajasthan Tamilnadu Telangana Andhra Pradesh Punjab Haryana Bihar Odisha Assam India Indian Hindi Tamil Telugu Kannada Malayalam Marathi Bengali Gujarati Punjabi Urdu bhai didi anna akka yaar ji haan nahi accha achha chalo theek Abdul Rahman Khan'''
for word in india.lower().split():
    words[word] = max(words.get(word, 0), 25000)
out = ''.join(f'{w} {c}\n' for w,c in sorted(words.items(), key=lambda v: (-v[1],v[0])))
(root/'Resources/en.txt').write_text(out)
(root/'Resources/lexicon-manifest.json').write_text(json.dumps({'source':'https://github.com/hermitdave/FrequencyWords','revision':'525f9b560de45753a5ea01069454e72e9aa541c6','path':'content/2018/en/en_50k.txt','source_sha256':hashlib.sha256(source.read_bytes()).hexdigest(),'bundled_sha256':hashlib.sha256(out.encode()).hexdigest(),'words':len(words),'license':'CC-BY-SA-4.0','changes':'ASCII English word filtering plus original India supplement'},indent=2)+'\n')
